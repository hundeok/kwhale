// lib/data/datasources/kw_local_ds.dart
//
// KWLocalDS
// - Hive 기반 K-Whale 로컬 스토리지 레이어
// - ingest 단계에서 ParsedRow 단위로 들어오는 데이터를 버퍼에 쌓았다가
//   flushBuffers()에서 한 번에 Hive에 커밋하는 구조
// - persons / filings / assets / holdings / geo / stats / indexes 기본 6박스 + α
// - 선택 박스: richFilings (있으면 리치 신고서/뉴스/메타 용도로 사용)
//
// ⚠️ 중요 포인트 (리포지토리/인제스트 최신판과 맞춘 버전):
// 1) 추가 필드 저장
//    - asset 에 ownerId 같이 넣어서 이후 repo 단에서 person → asset 역추적 시 fallback 가능
//    - ✅ 이번판: assetKind(표준화된 스키마 필드)도 같이 저장해둔다
//    - stats 저장 시 vehicleStats / notes 같은 확장 필드도 살려서 저장
// 2) filing 인덱스
//    - filing_by_person:<personId> → 그 사람이 제출한 filingId[]
//    - ingest 시 ParsedRow.filing 이 들어올 때마다 인덱스에 같이 추가
// 3) optional richFilings
//    - 박스가 있으면 거기에 putRichFilings()로 저장
//    - 없으면 조용히 무시 (앱은 계속 동작해야 함)
// 4) person 누적
//    - 같은 사람으로 여러 row가 들어와도 assetCount, regionHint, aliases, roles 를
//      가능한 한 “누적/보강” 방식으로 저장
//
// ※ 여기서는 “돌다가 깨지지 않게” 수준까지만 디펜시브 하고,
//   나머지 ‘말도 안 되는’ 케이스는 조용히 skip 한다.
//   (repo 단에서 한 번 더 방어하니까 여기서 과잉 방어 안 함)

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:hive/hive.dart';

import '../../core/services/hive_service.dart';
import '../../shared/codec/kw_json_codec.dart';
import '../../domain/entities/meta.dart'; // SeedMeta, KWStatsSnapshot 등
import '../constants/index_keys.dart';

/// 스키마 버전 메타 키 (마이그레이션/클리어 트리거용)
/// 주의: 버전이 바뀌면 현재는 clearAll()로 전량 초기화한다.
/// → prod에서 마이그레이션 유지 전략이 필요하면 여기 로직 확장해야 함.
const _kwSchemaMetaKey = 'kw:schemaVersion';
// ✅ assetKind 필드 영구 저장 반영으로 2로 올림
const int _kwSchemaVersion = 2;

/// 로컬 K-Whale 스토리지 핸들러
///
/// Hive 박스 구조:
///
/// - persons   : personId -> Map{
///                 id, name, org, title, ...
///                 // ✅ 이번판부터: assetCount, regionHint, aliases, roles 도 들어올 수 있음
///               }
///
/// - filings   : filingId -> Map{
///                 id,
///                 personId,
///                 registeredDate,
///               }
///               ⚠ 이건 domain/entities/filing.dart 의 Filing 이 아님.
///               여기 저장되는 건 "FilingStub" (재산신고서 제출 묶음의 최소 메타)
///               즉, URL/제목/출처/요약 같은 뉴스/공시 정보는 전혀 없다.
///               → 필요하면 richFilings 박스에 따로 저장
///
/// - assets    : assetId  -> Map{
///                 id, filingId, type, subType, detail,
///                 valuation, owner, ownerId, difference,
///                 address, latitude, longitude, updatedAt,
///                 personId, declaredPeriod, locationId, category,
///                 // ✅ 2판부터:
///                 assetKind,
///               }
///               (domain/entities/asset.dart 과 거의 1:1 대응 + ownerId/assetKind 보강)
///
/// - holdings  : holdingId -> Map{
///                 id, assetId, name, shares
///               }
///               (domain/entities/equity_holding.dart 의 Holding 최소 필드 대응)
///
/// - geo       : geoId -> Map{
///                 id, assetId, sido, gu, dong,
///                 address, lat, lng
///               }
///
/// - stats     : misc 스냅샷/메타
///               - 'latest'   -> Dashboard snapshot(Map)
///               - 'seedMeta' -> SeedMeta 저장(Map)
///
/// - indexes   : 인덱스 key(String) -> List<String>
///               예) 'hold_by_asset:<assetId>'         -> [holdingId, ...]
///                   'asset_by_person:<personId>'      -> [assetId,   ...]
///                   'holding_by_person:<personId>'    -> [holdingId, ...]
///                   'filing_by_person:<personId>'     -> [filingId,  ...]  ← ✅ 최신 repo 와 맞춤
///
/// - richFilings (선택): filingId -> Map{... 뉴스/공시/원본 텍스트 ...}
class KWLocalDS {
  KWLocalDS(this._hive);

  final HiveService _hive;

  // 필수 박스들
  late final Box<dynamic> persons;
  late final Box<dynamic> filings;
  late final Box<dynamic> assets;
  late final Box<dynamic> holdings;
  late final Box<dynamic> geo;
  late final Box<dynamic> stats; // latest snapshot 및 seedMeta 저장(Map)
  late final Box<dynamic> indexes; // key -> List<String>

  // 선택 박스 (없어도 앱은 돌아가야 함)
  late final Box<dynamic>? richFilings;

  bool _initialized = false;

  // ─────────────────────────────────────────────────────────
  // init / clear
  // ─────────────────────────────────────────────────────────

  /// HiveService.init()이 끝난 뒤 호출되어야 함.
  ///
  /// - openKWhaleBoxes()
  /// - 스키마 버전 확인 후 필요 시 clearAll()
  Future<void> init() async {
    if (_initialized) return;

    await _hive.openKWhaleBoxes();
    persons = _hive.kwPersonsBox;
    filings = _hive.kwFilingsBox;
    assets = _hive.kwAssetsBox;
    holdings = _hive.kwHoldingsBox;
    geo = _hive.kwGeoBox;
    stats = _hive.kwStatsBox;
    indexes = _hive.kwIndexesBox;

    // 선택 richFilings 박스는 있을 수도, 없을 수도 있음
    Box<dynamic>? maybeRich;
    try {
      maybeRich = _hive.kwRichFilingsBox;
    } catch (_) {
      maybeRich = null;
    }
    richFilings = maybeRich;

    // 스키마 버전 체크
    final cur = indexes.get(_kwSchemaMetaKey) as int?;
    if (cur == null || cur != _kwSchemaVersion) {
      // 현재 전략: 불일치 시 전량 초기화 (seedMeta 포함 날아감)
      // → ingest 재실행으로 다시 채울 걸 가정.
      await clearAll();
      await indexes.put(_kwSchemaMetaKey, _kwSchemaVersion);
    }

    _initialized = true;
  }

  Future<void> clearAll() async {
    if (!_initialized) return;
    await Future.wait([
      persons.clear(),
      filings.clear(),
      assets.clear(),
      holdings.clear(),
      geo.clear(),
      stats.clear(),
      indexes.clear(),
      if (richFilings != null) richFilings!.clear(),
    ]);
  }

  /// 현재 로컬 DB에 최소한의 데이터라도 들어있는지
  bool hasAnyData() {
    if (!_initialized) return false;
    return persons.isNotEmpty ||
        assets.isNotEmpty ||
        holdings.isNotEmpty ||
        filings.isNotEmpty ||
        (richFilings != null && richFilings!.isNotEmpty);
  }

  // ─────────────────────────────────────────────────────────
  // SeedMeta 관리 (데이터셋 버전/통계)
  // ─────────────────────────────────────────────────────────

  Future<SeedMeta?> getSeedMeta() async {
    if (!_initialized) return null;
    final raw = stats.get('seedMeta');
    if (raw is! Map) return null;
    try {
      return SeedMeta.fromMap(Map<String, dynamic>.from(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> putSeedMeta(SeedMeta meta) async {
    if (!_initialized) return;
    await stats.put('seedMeta', meta.toMap());
  }

  // ─────────────────────────────────────────────────────────
  // Low-level batch writers
  // ─────────────────────────────────────────────────────────

  Future<void> putPersons(Map<String, Map<String, dynamic>> m) async {
    if (!_initialized || m.isEmpty) return;
    await persons.putAll(m);
  }

  /// FilingStub들을 filings 박스에 넣는다.
  /// shape:
  /// {
  ///   'id': <filingId>,
  ///   'personId': <personId>,
  ///   'registeredDate': <ISO8601 UTC>,
  /// }
  /// ⚠ 여기서는 최소 필드만 넣고, 원문/뉴스는 richFilings 박스에 따로 넣는다.
  Future<void> putFilings(Map<String, Map<String, dynamic>> m) async {
    if (!_initialized || m.isEmpty) return;
    await filings.putAll(m);
  }

  Future<void> putAssets(Map<String, Map<String, dynamic>> m) async {
    if (!_initialized || m.isEmpty) return;
    await assets.putAll(m);
  }

  Future<void> putHoldings(Map<String, Map<String, dynamic>> m) async {
    if (!_initialized || m.isEmpty) return;
    await holdings.putAll(m);
  }

  Future<void> putGeos(Map<String, Map<String, dynamic>> m) async {
    if (!_initialized || m.isEmpty) return;
    await geo.putAll(m);
  }

  /// 선택 richFilings 박스에 대한 writer (있을 때만)
  Future<void> putRichFilings(Map<String, Map<String, dynamic>> m) async {
    if (!_initialized || m.isEmpty) return;
    if (richFilings == null) return;
    await richFilings!.putAll(m);
  }

  /// 대시보드(통계) 스냅샷 저장
  ///
  /// ✅ repo(KWRepositoryImpl)에서 기대하는 필드와 일치하도록 저장
  /// - overview, averages, assetComposition, highestHolders, realEstateAgg
  /// - vehicleStats, notes 도 그대로 넣음
  Future<void> putStatsSnapshot(KWStatsSnapshot s) async {
    if (!_initialized) return;
    await stats.put('latest', {
      'exportDate': s.exportDate?.toIso8601String(),
      'totalPersons': s.totalPersons,
      'overview': s.overview,
      'averages': s.averages,
      'assetComposition': s.assetComposition
          .map(
            (c) => {
              'type': c.type,
              'totalValuation': c.totalValuation,
              'count': c.count,
              'percentage': c.percentage,
            },
          )
          .toList(growable: false),
      'highestHolders': {
        'netWorth': _holderToMap(s.highestHolders.netWorth),
        'securities': _holderToMap(s.highestHolders.securities),
        'digitalAssets': _holderToMap(s.highestHolders.digitalAssets),
        'realEstate': _holderToMap(s.highestHolders.realEstate),
        'movableAssets': _holderToMap(s.highestHolders.movableAssets),
        'otherAssets': _holderToMap(s.highestHolders.otherAssets),
      },
      'realEstateAgg': s.realEstateAgg
          .map(
            (g) => {
              'level': g.level,
              'locationName': g.locationName,
              'totalAssets': g.totalAssets,
              'totalPersons': g.totalPersons,
              'totalValuation': g.totalValuation,
              'parent': g.parent,
            },
          )
          .toList(growable: false),
      // ✅ 확장 필드
      'vehicleStats': s.vehicleStats,
      'notes': s.notes,
    });
  }

  /// 대시보드(통계) 스냅샷 조회
  ///
  /// ingest 이후 대시보드가 "-"로 뜨는 케이스를 막으려면
  /// repo 단에서 이걸 먼저 물고, 없으면 빈 스냅샷을 만들어 쓰면 된다.
  KWStatsSnapshot? getLatestStatsSnapshot() {
    if (!_initialized) return null;
    final raw = stats.get('latest');
    if (raw is! Map) return null;
    try {
      return KWStatsSnapshot.fromMap(
        Map<String, dynamic>.from(raw),
      );
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _holderToMap(KWHoldItem i) => {
        'name': i.name,
        'org': i.org,
        'title': i.title,
        'amount': i.amount,
      };

  // ─────────────────────────────────────────────────────────
  // Index maintenance (batch 우선)
  // ─────────────────────────────────────────────────────────

  Future<void> addIndexValue(String key, String id) async {
    if (!_initialized) return;
    final curDyn = indexes.get(key);
    if (curDyn == null) {
      await indexes.put(key, <String>[id]);
      return;
    }
    final list = (curDyn as List).cast<String>();
    if (!list.contains(id)) {
      final next = List<String>.from(list)..add(id);
      await indexes.put(key, next);
    }
  }

  Future<void> addIndexValues(String key, Iterable<String> ids) async {
    if (!_initialized) return;
    final curDyn = indexes.get(key, defaultValue: const <String>[]);
    final cur = (curDyn as List).cast<String>();
    final set = <String>{...cur, ...ids};
    await indexes.put(key, set.toList());
  }

  // ─────────────────────────────────────────────────────────
  // 고수준 인덱스 쿼리 헬퍼
  // ─────────────────────────────────────────────────────────

  /// hold_by_asset:<assetId> → holdings 레코드들(Map형식) 가져오기
  List<Map<String, dynamic>> getHoldingsByAsset(String assetId) {
    if (!_initialized) return const <Map<String, dynamic>>[];

    final idxKey = '$idxHoldByAssetPrefix$assetId';
    final rawIds = indexes.get(idxKey);
    final holdingIds = (rawIds is List)
        ? rawIds.whereType<String>().toList()
        : const <String>[];

    if (holdingIds.isEmpty) return const <Map<String, dynamic>>[];

    final out = <Map<String, dynamic>>[];
    for (final hid in holdingIds) {
      final obj = holdings.get(hid);
      if (obj is! Map) continue;
      out.add(Map<String, dynamic>.from(obj));
    }
    return out;
  }

  /// holding_by_person:<personId> → Holding[] (Map 형태)
  List<Map<String, dynamic>> getHoldingsByPerson(String personId) {
    if (!_initialized) return const <Map<String, dynamic>>[];

    final idxKey = '$idxHoldingByPersonPrefix$personId';
    final rawIds = indexes.get(idxKey);
    final holdingIds = (rawIds is List)
        ? rawIds.whereType<String>().toList()
        : const <String>[];

    if (holdingIds.isEmpty) return const <Map<String, dynamic>>[];

    final out = <Map<String, dynamic>>[];
    for (final hid in holdingIds) {
      final obj = holdings.get(hid);
      if (obj is! Map) continue;
      out.add(Map<String, dynamic>.from(obj));
    }
    return out;
  }

  /// asset_by_person:<personId> → Asset[] (Map 형태)
  List<Map<String, dynamic>> getAssetsByPerson(String personId) {
    if (!_initialized) return const <Map<String, dynamic>>[];

    final idxKey = '$idxAssetByPersonPrefix$personId';
    final rawIds = indexes.get(idxKey);
    final assetIds = (rawIds is List)
        ? rawIds.whereType<String>().toList()
        : const <String>[];

    if (assetIds.isEmpty) return const <Map<String, dynamic>>[];

    final out = <Map<String, dynamic>>[];
    for (final aid in assetIds) {
      final obj = assets.get(aid);
      if (obj is! Map) continue;
      out.add(Map<String, dynamic>.from(obj));
    }
    return out;
  }

  /// filing_by_person:<personId> → FilingStub[] (Map 형태)
  /// ✅ repo 단에서 getFilingsByPerson(...) 쪽이 이걸 먼저 본다.
  List<Map<String, dynamic>> getFilingsByPerson(String personId) {
    if (!_initialized) return const <Map<String, dynamic>>[];

    final idxKey = '$idxFilingByPersonPrefix$personId';
    final rawIds = indexes.get(idxKey);
    final List<String> filingIds = (rawIds is List)
        ? rawIds.whereType<String>().toList()
        : const <String>[];

    if (filingIds.isEmpty) return const <Map<String, dynamic>>[];

    final out = <Map<String, dynamic>>[];
    for (final fid in filingIds) {
      final obj = filings.get(fid);
      if (obj is! Map) continue;
      out.add(Map<String, dynamic>.from(obj));
    }
    return out;
  }

  /// Person 단건 raw map (KWPerson shape에 해당)
  Map<String, dynamic>? getPersonRaw(String personId) {
    if (!_initialized) return null;
    final obj = persons.get(personId);
    if (obj is! Map) return null;
    return Map<String, dynamic>.from(obj);
  }

  /// Asset 단건 raw map (KWAsset shape에 해당)
  Map<String, dynamic>? getAssetRaw(String assetId) {
    if (!_initialized) return null;
    final obj = assets.get(assetId);
    if (obj is! Map) return null;
    return Map<String, dynamic>.from(obj);
  }

  /// FilingStub 단건 raw map
  ///
  /// shape:
  /// {
  ///   'id': <filingId>,
  ///   'personId': <personId>,
  ///   'registeredDate': <ISO8601 UTC>,
  /// }
  ///
  /// (이건 domain/entities/filing.dart 의 Filing 아님!)
  Map<String, dynamic>? getFilingRaw(String filingId) {
    if (!_initialized) return null;
    final obj = filings.get(filingId);
    if (obj is! Map) return null;
    return Map<String, dynamic>.from(obj);
  }

  /// 선택 richFilings 박스에서 리치 신고서 1건 조회
  Map<String, dynamic>? getRichFilingRaw(String filingId) {
    if (!_initialized) return null;
    if (richFilings == null) return null;
    final obj = richFilings!.get(filingId);
    if (obj is! Map) return null;
    return Map<String, dynamic>.from(obj);
  }

  // ─────────────────────────────────────────────────────────
  // Helpers
  // ─────────────────────────────────────────────────────────

  static String _yyyymm(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}';

  static String _normalizeOrgKey(String? org) {
    if (org == null) return '';
    return org.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  static String _tileKey(
    double lat,
    double lng, {
    int zoom = tileZoomDefault,
  }) {
    // WebMercator tile calc
    final n = math.pow(2.0, zoom);
    final x = ((lng + 180.0) / 360.0 * n).floor();
    final latRad = lat * math.pi / 180.0;
    final y = (
            (1.0 -
                        math.log(
                              math.tan(latRad) + 1 / math.cos(latRad),
                            ) /
                            math.pi) /
                    2.0 *
                    n)
        .floor();
    return '$zoom/$x/$y';
  }

  // ─────────────────────────────────────────────────────────
  // High-level buffered write (배치 인제스트)
  //
  // ingestFromAssets()에서 수천 건 단위로 bufferParsedRow() 호출,
  // 마지막에 flushBuffers()로 일괄 커밋.
  // ─────────────────────────────────────────────────────────

  /// 엔티티 버퍼 (아직 Hive에 쓰기 전 임시 저장소)
  final Map<String, Map<String, dynamic>> _bufPersons = {};
  final Map<String, Map<String, dynamic>> _bufFilings = {};
  final Map<String, Map<String, dynamic>> _bufAssets = {};
  final Map<String, Map<String, dynamic>> _bufHoldings = {};
  final Map<String, Map<String, dynamic>> _bufGeos = {};

  /// 인덱스 배치 버퍼: key -> Set<id>
  final Map<String, Set<String>> _idxBatch = {};

  /// 기타 비동기 대기 풀(필요 시)
  final List<Future> _pending = [];

  /// ParsedRow 하나를 버퍼에 쌓고 인덱스도 갱신
  ///
  /// - r.person  → persons 박스
  /// - r.filing  → filings 박스 (FilingStub shape)
  /// - r.asset   → assets 박스 (ownerId + assetKind 포함)
  /// - r.holdings→ holdings 박스 (+ 인덱스)
  /// - r.geo     → geo 박스(+ geo 관련 인덱스)
  /// - filing_by_person 인덱스 갱신 ← ✅ 추가
  ///
  /// ✅ 이번판 보강:
  /// - 같은 person이 여러 row로 들어와도 assetCount를 누적
  /// - geo 정보가 있으면 person에 regionHint를 한 번만 심어줌
  /// - 이미 Hive에 있던 person도 이어서 누적
  /// - ParsedRow.person 에 aliases / roles 들어오면 그대로 저장
  /// - ParsedRow.asset 에서 표준화된 assetKind(있을 때)를 같이 저장 → 이후 repo 쪽에서
  ///   a.assetKind 우선 사용 → 없으면 type/category heuristic 으로 폴백 (kw_providers.dart 와 맞춤)
  void bufferParsedRow(ParsedRow r) {
    // ─────────────────────────────────────────────────────
    // Person (KWPerson shape) - 누적형으로 보강
    // ─────────────────────────────────────────────────────

    // 1) 현재 버퍼에 이 사람 데이터가 있는지
    final prevBuf = _bufPersons[r.person.id];

    // 2) 버퍼에는 없지만 Hive에는 있는지 (재-ingest / 부분 ingest 대비)
    Map<String, dynamic>? prevHive;
    if (prevBuf == null && persons.isOpen) {
      final raw = persons.get(r.person.id);
      if (raw is Map) {
        prevHive = Map<String, dynamic>.from(raw);
      }
    }

    // 3) geo → regionHint 후보 만들기
    final regionHintFromGeo = r.geo != null
        ? [
            r.geo!.sido ?? '',
            r.geo!.gu ?? '',
            r.geo!.dong ?? '',
          ].where((e) => e.trim().isNotEmpty).join(' ')
        : null;

    // 4) 머지 (새로 온 값이 우선, 그다음 버퍼, 그다음 Hive)
    final mergedPerson = <String, dynamic>{
      // 기본 필드 (지금 들어온 Row 기준이 우선)
      'id': r.person.id,
      'name': r.person.name,
      'org': r.person.org,
      'title': r.person.title,
      // Hive에 있던 값
      if (prevHive != null) ...prevHive,
      // 같은 ingest 사이클에서 이미 누적 중이던 값
      if (prevBuf != null) ...prevBuf,
      // ✅ 새로 들어온 aliases / roles 가 있으면 이번 row에서 우선으로 덮어씀
      if (r.person.aliases != null) 'aliases': r.person.aliases,
      if (r.person.roles != null) 'roles': r.person.roles,
    };

    // 5) assetCount 누적 (없으면 0에서 시작)
    final prevCount = (mergedPerson['assetCount'] is num)
        ? (mergedPerson['assetCount'] as num).toInt()
        : 0;
    mergedPerson['assetCount'] = prevCount + 1;

    // 6) regionHint 없으면 geo에서 채움
    final hasRegionHint = (mergedPerson['regionHint'] is String) &&
        (mergedPerson['regionHint'] as String).trim().isNotEmpty;
    if (!hasRegionHint &&
        regionHintFromGeo != null &&
        regionHintFromGeo.isNotEmpty) {
      mergedPerson['regionHint'] = regionHintFromGeo;
    }

    // → 최종 person 버퍼에 저장
    _bufPersons[r.person.id] = mergedPerson;

    // ─────────────────────────────────────────────────────
    // FilingStub shape
    // ─────────────────────────────────────────────────────
    _bufFilings[r.filing.id] = {
      'id': r.filing.id,
      'personId': r.filing.personId,
      'registeredDate': r.filing.registeredDate.toIso8601String(),
    };

    // ─────────────────────────────────────────────────────
    // Asset (domain Asset과 최대한 호환되는 키) + ownerId + assetKind 추가
    // ─────────────────────────────────────────────────────
    _bufAssets[r.asset.id] = {
      'id': r.asset.id,
      'filingId': r.asset.filingId,
      'type': r.asset.type.name,
      'subType': r.asset.subType,
      'detail': r.asset.detail,
      'valuation': r.asset.valuation,
      // ✅ 이름 + ID 둘 다 저장 (repo fallback용)
      'owner': r.asset.owner.name,
      'ownerId': r.person.id,
      'difference': r.asset.difference,
      'address': r.asset.address,
      'latitude': r.asset.latitude,
      'longitude': r.asset.longitude,
      // ✅ 표준 필드 그대로
      'personId': r.asset.personId,
      'declaredPeriod': r.asset.declaredPeriod,
      'locationId': r.asset.locationId,
      'category': r.asset.category,
      // ✅ ingest 에서 온 표준화 자산 타입 (있으면)
      'assetKind': r.asset.assetKind,
      // ingest 시각을 updatedAt으로 넣어서 후단에서 null 안보게
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    };

    // ─────────────────────────────────────────────────────
    // Holdings (KWHolding shape)
    // ─────────────────────────────────────────────────────
    for (final h in r.holdings) {
      _bufHoldings[h.id] = {
        'id': h.id,
        'assetId': h.assetId,
        'name': h.name,
        'shares': h.shares,
      };

      // 인덱스: hold_by_asset:<assetId>
      final holdKeyByAsset = '$idxHoldByAssetPrefix${h.assetId}';
      (_idxBatch[holdKeyByAsset] ??= <String>{}).add(h.id);

      // 인덱스: holding_by_person:<personId>
      final holdKeyByPerson = '$idxHoldingByPersonPrefix${r.person.id}';
      (_idxBatch[holdKeyByPerson] ??= <String>{}).add(h.id);
    }

    // ─────────────────────────────────────────────────────
    // Geo
    // ─────────────────────────────────────────────────────
    if (r.geo != null) {
      _bufGeos[r.geo!.id] = {
        'id': r.geo!.id,
        'assetId': r.geo!.assetId,
        'sido': r.geo!.sido,
        'gu': r.geo!.gu,
        'dong': r.geo!.dong,
        'address': r.geo!.address,
        'lat': r.geo!.lat,
        'lng': r.geo!.lng,
      };
    }

    // ─────────────────────────────────────────────────────
    // ── 인덱스 배치 수집 ────────────────────────────────
    // ─────────────────────────────────────────────────────

    // 1) person_by_org:<normalizedOrg>
    final orgKey = '$idxPersonByOrgPrefix${_normalizeOrgKey(r.person.org)}';
    (_idxBatch[orgKey] ??= <String>{}).add(r.person.id);

    // 2) idx_asset_by_type:<assetType>
    final typeKey = '$idxAssetByTypePrefix${r.asset.type.name}';
    (_idxBatch[typeKey] ??= <String>{}).add(r.asset.id);

    // 3) idx_asset_by_type_date:<assetType>:<yyyymm>
    final ymKey =
        '$idxAssetByTypeDatePrefix${r.asset.type.name}:${_yyyymm(r.filing.registeredDate)}';
    (_idxBatch[ymKey] ??= <String>{}).add(r.asset.id);

    // 4) idx_geo_tile:<z>/<x>/<y> (부동산 좌표 있는 경우만)
    if (r.asset.latitude != null && r.asset.longitude != null) {
      final tk = _tileKey(
        r.asset.latitude!,
        r.asset.longitude!,
        zoom: tileZoomDefault,
      );
      final gKey = '$idxGeoByTilePrefix$tk';
      (_idxBatch[gKey] ??= <String>{}).add(r.asset.id);
    }

    // 5) asset_by_person:<personId>
    final assetByPersonKey = '$idxAssetByPersonPrefix${r.person.id}';
    (_idxBatch[assetByPersonKey] ??= <String>{}).add(r.asset.id);

    // 6) filing_by_person:<personId>  ← ✅ repo 가 이걸 먼저 본다
    final filingByPersonKey = '$idxFilingByPersonPrefix${r.person.id}';
    (_idxBatch[filingByPersonKey] ??= <String>{}).add(r.filing.id);
  }

  /// 버퍼 내용을 Hive 박스에 커밋
  ///
  /// - putAll() 호출 중에 우리가 _buf*를 수정하면 Concurrent modification 가능하므로
  ///   매번 copy 만들어서 넣고 원본 clear
  /// - 인덱스(_idxBatch)도 한 번에 addIndexValues()
  Future<void> flushBuffers() async {
    if (!_initialized) return;

    // 1) 엔티티 배치 커밋 (copy → putAll → clear)
    if (_bufPersons.isNotEmpty) {
      final copy = Map<String, Map<String, dynamic>>.from(_bufPersons);
      await putPersons(copy);
      _bufPersons.clear();
    }
    if (_bufFilings.isNotEmpty) {
      final copy = Map<String, Map<String, dynamic>>.from(_bufFilings);
      await putFilings(copy);
      _bufFilings.clear();
    }
    if (_bufAssets.isNotEmpty) {
      final copy = Map<String, Map<String, dynamic>>.from(_bufAssets);
      await putAssets(copy);
      _bufAssets.clear();
    }
    if (_bufHoldings.isNotEmpty) {
      final copy = Map<String, Map<String, dynamic>>.from(_bufHoldings);
      await putHoldings(copy);
      _bufHoldings.clear();
    }
    if (_bufGeos.isNotEmpty) {
      final copy = Map<String, Map<String, dynamic>>.from(_bufGeos);
      await putGeos(copy);
      _bufGeos.clear();
    }

    // 2) 인덱스 배치 커밋
    if (_idxBatch.isNotEmpty) {
      for (final e in _idxBatch.entries) {
        await addIndexValues(e.key, e.value);
      }
      _idxBatch.clear();
    }

    // 3) 기타 대기 Futures
    if (_pending.isNotEmpty) {
      final list = List<Future>.from(_pending);
      _pending.clear();
      await Future.wait(list);
    }

    if (kDebugMode) {
      // 디버깅 시 버퍼/인덱스가 다 비워졌는지 확인
      assert(_bufPersons.isEmpty &&
          _bufFilings.isEmpty &&
          _bufAssets.isEmpty &&
          _bufHoldings.isEmpty &&
          _bufGeos.isEmpty &&
          _idxBatch.isEmpty);
    }
  }

  // ─────────────────────────────────────────────────────────
  // Warmup / SearchIndex stub (확장 포인트)
  // ─────────────────────────────────────────────────────────

  /// 초기 화면 체감속도 개선을 위한 워밍업 훅.
  /// 예: 대시보드 스냅샷/핫 랭킹 등을 한 번 읽어
  /// OS FS cache에 올려서 cold start TTFB 줄이기.
  Future<void> warmupTopData() async {
    if (!_initialized) return;
    // stats.get('latest');
    return;
  }

  /// 검색 인덱스(초성/토큰 등)가 없으면 만드는 훅.
  /// 지금은 no-op.
  Future<void> buildSearchIndexIfNeeded() async {
    if (!_initialized) return;
    return;
  }
}
