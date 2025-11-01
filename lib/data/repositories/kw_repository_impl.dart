// lib/data/repositories/kw_repository_impl.dart
//
// KWRepositoryImpl (보강 최종판)
//
// ✅ 이번에 추가/보강된 것들
// 1) queryMapByBBox(...) 에서 lat/lng 변종 키('lat','lng') + 문자열까지 흡수
// 2) queryMapByBBox(...) 타입 필터 시 'type' / 'typeName' / 'category' 셋 다 본다
// 3) listPersons(...) 에서 실제 Person.fromMap 이 만든 roles[] 기준으로도 필터
//    (옛날 덤프가 'role' 단수로 넣은 것도 여전히 지원)
// 4) getFiling(...) 이 rich 에 없으면 일반 filings 박스도 한 번 더 본다
// 5) listAssetsByPerson(...) 풀스캔 fallback 에서 'person_id', 'ownerId', 'personName' 등
//    구버전 키도 한 번 더 본다
//
// ✅ 한 번 더 보강한 것
// A) loadDashboardSnapshot() 할 때 인제스트가 이미 topAssetRankings 배열로
//    넣어준 경우 그걸 그대로 쓰고, 없을 때만 highestHolders → 변환로직을 탄다.
// B) stats['overview'], stats['averages'] 안에 문자열 섞여 있어도 안전하게 num 캐스팅.
// C) Filing 이 리치 포맷일 때 personId / registeredDate 대신
//    personIds[0] / publishedAt 도 함께 본다.
// D) (NEW) 도메인 인터페이스랑 맞추려고
//    - loadPersonSnapshot(...)
//    - getAssetsByPerson(...)
//    - getFilingsByPerson(...)
//    - getAllAssets(...)
//    - getAllFilings(...)
//    5개를 구현했다.
// E) queryMapByBBox(...) 에서 bbox 안에 들어온 애들만 집계하도록 좌표 재확인.
// F) getAllFilings() 도 rich 우선 → 일반 → 실패 시 skip 순서로 안전하게.

import 'package:collection/collection.dart';

import '../../core/common/kw_types.dart';
import '../datasources/kw_local_ds.dart';
import '../../domain/repositories/kw_repository.dart';
import '../../domain/entities/asset.dart';
import '../../domain/entities/person.dart';
import '../../domain/entities/equity_holding.dart';
import '../../domain/entities/filing.dart';
import '../../domain/entities/meta.dart';
import '../constants/index_keys.dart'; // filing_by_person, asset_by_person, hold_by_asset, geo 등

class KWRepositoryImpl implements KWRepository {
  final KWLocalDS local;
  KWRepositoryImpl(this.local);

  // ---------------------------------------------------------------------------
  // 0. 메타/상태
  // ---------------------------------------------------------------------------
  @override
  Future<SeedMeta?> getSeedMeta() async {
    // 옛 버전은 stats에 latestMeta로만 들어간 적이 있어서 둘 다 본다.
    final raw = local.stats.get('seedMeta') ?? local.stats.get('latestMeta');
    if (raw is! Map) return null;
    return SeedMeta.fromMap(Map<String, dynamic>.from(raw));
  }

  @override
  Future<bool> hasDatasetVersion(String version) async {
    final meta = await getSeedMeta();
    if (meta == null) return false;
    return meta.version == version;
  }

  // ---------------------------------------------------------------------------
  // 1. 대시보드 / 통계
  // ---------------------------------------------------------------------------
  @override
  Future<DashboardSnapshotVM> loadDashboardSnapshot() async {
    final raw = local.stats.get('latest');
    final s = (raw is Map)
        ? Map<String, dynamic>.from(raw)
        : const <String, dynamic>{};

    // exportDate
    final exportDate = s['exportDate'] != null
        ? DateTime.tryParse(s['exportDate'].toString())?.toUtc()
        : null;

    // totalPersons (overview에도 있을 수 있다)
    int _extractTotalPersons(Map<String, dynamic> src) {
      if (src['totalPersons'] is num) {
        return (src['totalPersons'] as num).toInt();
      }
      if (src['totalPersons'] is String) {
        final parsed =
            int.tryParse((src['totalPersons'] as String).replaceAll(',', ''));
        if (parsed != null) return parsed;
      }
      if (src['overview'] is Map) {
        final ov = Map<String, dynamic>.from(src['overview'] as Map);
        final v = ov['totalPersons'];
        if (v is num) return v.toInt();
        if (v is String) {
          final parsed = int.tryParse(v.replaceAll(',', ''));
          if (parsed != null) return parsed;
        }
      }
      return 0;
    }

    final totalPersons = _extractTotalPersons(s);

    // overview
    final Map<String, num> overviewCards;
    if (s['overview'] is Map) {
      final tmp = Map<String, dynamic>.from(s['overview'] as Map);
      overviewCards = tmp.map(
        (key, value) => MapEntry(key, _asNum(value) ?? 0),
      );
    } else {
      overviewCards = const <String, num>{};
    }

    // averages
    final Map<String, num> averagesCards;
    if (s['averages'] is Map) {
      final tmp = Map<String, dynamic>.from(s['averages'] as Map);
      averagesCards = tmp.map(
        (key, value) => MapEntry(key, _asNum(value) ?? 0),
      );
    } else {
      averagesCards = const <String, num>{};
    }

    // assetComposition
    final assetCompositionList = (s['assetComposition'] is List)
        ? (s['assetComposition'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(growable: false)
        : const <Map<String, dynamic>>[];

    // topAssetRankings (있으면 그대로, 없으면 highestHolders 변환)
    final topAssetRankings = _extractTopAssetRankingsFromAny(s);

    // realEstateAgg
    final realEstateAggList = (s['realEstateAgg'] is List)
        ? (s['realEstateAgg'] as List)
            .whereType<Map>()
            .map((g) => Map<String, dynamic>.from(g))
            .toList(growable: false)
        : const <Map<String, dynamic>>[];

    // vehicleStats
    final vehicleStats = _extractVehicleStats(s['vehicleStats']);

    // notes
    final dynamic notesRaw = s['notes'];
    final List<String> notesList = switch (notesRaw) {
      List l => l
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList(growable: false),
      String s when s.trim().isNotEmpty => <String>[s.trim()],
      _ => const <String>[],
    };

    return DashboardSnapshotVM(
      exportDate: exportDate,
      totalPersons: totalPersons,
      overviewCards: overviewCards,
      averagesCards: averagesCards,
      assetComposition: assetCompositionList,
      topAssetRankings: topAssetRankings,
      realEstateAgg: realEstateAggList,
      vehicleStats: vehicleStats,
      notes: notesList,
    );
  }

  @override
  Future<RealEstateStatsVM> loadRealEstateStats() async {
    final raw = local.stats.get('latest');
    final s = (raw is Map)
        ? Map<String, dynamic>.from(raw)
        : const <String, dynamic>{};

    final realEstateAggList = (s['realEstateAgg'] is List)
        ? (s['realEstateAgg'] as List)
            .whereType<Map>()
            .map((g) => Map<String, dynamic>.from(g))
            .toList(growable: false)
        : const <Map<String, dynamic>>[];

    final rows = realEstateAggList
        .map(
          (g) => <String, dynamic>{
            'regionName': g['locationName']?.toString() ?? '',
            'assetCount':
                g['totalAssets'] is num ? (g['totalAssets'] as num).toInt() : 0,
            'personCount': g['totalPersons'] is num
                ? (g['totalPersons'] as num).toInt()
                : 0,
            'totalValuation': g['totalValuation'] is num
                ? (g['totalValuation'] as num).toInt()
                : 0,
          },
        )
        .toList(growable: false);

    return RealEstateStatsVM(rows: rows);
  }

  @override
  Future<VehicleStatsVM> loadVehicleStats() async {
    final raw = local.stats.get('latest');
    final s = (raw is Map)
        ? Map<String, dynamic>.from(raw)
        : const <String, dynamic>{};
    return _extractVehicleStats(s['vehicleStats']);
  }

  @override
  Future<TopHoldingsSectionVM> loadTopHoldingsSection({
    required String assetType,
    int limit = 100,
  }) async {
    final tops = await _buildTopHoldingsInternal(
      typeName: assetType,
      limit: limit,
    );

    final items = tops
        .map(
          (t) => <String, dynamic>{
            'label': t.name,
            'holders': t.holders,
            'totalValuation': t.totalValuation,
          },
        )
        .toList(growable: false);

    return TopHoldingsSectionVM(
      assetType: assetType,
      items: items,
    );
  }

  // ---------------------------------------------------------------------------
  // 2. 지도 / 공간 질의
  // ---------------------------------------------------------------------------
  @override
  Future<List<GeoPin>> queryMapByBBox(
    BBox bbox, {
    int zoom = tileZoomDefault,
    String? typeName,
  }) async {
    final sw = tileFromLatLng(bbox.minLat, bbox.minLng, zoom: zoom);
    final ne = tileFromLatLng(bbox.maxLat, bbox.maxLng, zoom: zoom);

    final pins = <String, _Agg>{};

    for (var x = sw.x; x <= ne.x; x++) {
      for (var y = ne.y; y <= sw.y; y++) {
        final idxKey = '$idxGeoByTilePrefix$zoom/$x/$y';
        final idsRaw = local.indexes.get(idxKey);
        final assetIds = (idsRaw is List)
            ? idsRaw.whereType<String>().toList()
            : const <String>[];
        if (assetIds.isEmpty) continue;

        for (final assetId in assetIds) {
          final aObj = local.assets.get(assetId);
          if (aObj is! Map) continue;
          final a = Map<String, dynamic>.from(aObj);

          // lat/lng 변종 + 문자열까지 흡수
          final lat = _asDouble(a['latitude'] ?? a['lat']);
          final lng = _asDouble(a['longitude'] ?? a['lng']);
          if (lat == null || lng == null) continue;
          if (!bbox.contains(lat, lng)) continue;

          // type / typeName / category 중 하나라도 일치하면 통과
          if (typeName != null && typeName.isNotEmpty) {
            final rawType = (a['type'] ?? a['typeName'] ?? '').toString().trim();
            final rawCat = (a['category'] ?? '').toString().trim();
            if (rawType != typeName && rawCat != typeName) {
              continue;
            }
          }

          final center = tileCenter(zoom, x, y);
          final tileKey = '$zoom/$x/$y';

          final agg = pins.putIfAbsent(
            tileKey,
            () => _Agg(center.lat, center.lng),
          );

          agg.count += 1;
          agg.total += (a['valuation'] is num) ? (a['valuation'] as num).toInt() : 0;
        }
      }
    }

    return pins.values
        .map(
          (e) => GeoPin(
            lat: e.lat,
            lng: e.lng,
            count: e.count,
            totalValuation: e.total,
          ),
        )
        .toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // 3. 검색
  // ---------------------------------------------------------------------------
  @override
  Future<SearchResult> search(
    String q, {
    int limitPerSection = 30,
  }) async {
    final query = q.trim().toLowerCase();
    if (query.isEmpty) {
      return const SearchResult(
        persons: [],
        assets: [],
        holdings: [],
      );
    }

    final personsHits = <SearchHit>[];
    final assetsHits = <SearchHit>[];
    final holdsHits = <SearchHit>[];

    String joinNonEmpty(List<String> parts, {String sep = ' · '}) {
      final filtered = parts.where((p) => p.trim().isNotEmpty).toList();
      if (filtered.isEmpty) return '';
      if (filtered.length == 1) return filtered.first;
      return filtered.join(sep);
    }

    // persons
    for (final key in local.persons.keys) {
      final obj = local.persons.get(key);
      if (obj is! Map) continue;
      final m = Map<String, dynamic>.from(obj);

      final name = (m['name'] ?? '').toString();
      final org = (m['org'] ?? '').toString();
      final title = (m['title'] ?? '').toString();

      final hay = '$name $org $title'.toLowerCase();
      if (hay.contains(query)) {
        personsHits.add(
          SearchHit(
            kind: 'person',
            id: m['id'] as String,
            title: name,
            subtitle: joinNonEmpty([org, title]),
          ),
        );
        if (personsHits.length >= limitPerSection) break;
      }
    }

    // assets
    for (final key in local.assets.keys) {
      final obj = local.assets.get(key);
      if (obj is! Map) continue;
      final a = Map<String, dynamic>.from(obj);

      final type = (a['type'] ?? a['typeName'] ?? '').toString();
      final detail = (a['detail'] ?? '').toString();
      final subType = (a['subType'] ?? '').toString();
      final address = (a['address'] ?? '').toString();

      final hay = '$detail $subType $type $address'.toLowerCase();
      if (hay.contains(query)) {
        assetsHits.add(
          SearchHit(
            kind: 'asset',
            id: a['id'] as String,
            title: detail.isEmpty ? type : detail,
            subtitle: joinNonEmpty([subType, type, address]),
          ),
        );
        if (assetsHits.length >= limitPerSection) break;
      }
    }

    // holdings
    for (final key in local.holdings.keys) {
      final obj = local.holdings.get(key);
      if (obj is! Map) continue;
      final h = Map<String, dynamic>.from(obj);

      final name = (h['name'] ?? '').toString();
      if (name.toLowerCase().contains(query)) {
        holdsHits.add(
          SearchHit(
            kind: 'holding',
            id: h['id'] as String,
            title: name,
            subtitle: '보유 수량 ${h['shares']}',
          ),
        );
        if (holdsHits.length >= limitPerSection) break;
      }
    }

    return SearchResult(
      persons: personsHits,
      assets: assetsHits,
      holdings: holdsHits,
    );
  }

  // ---------------------------------------------------------------------------
  // 4. 엔티티 direct access
  // ---------------------------------------------------------------------------
  @override
  Future<Person?> getPersonById(String personId) async {
    final obj = local.persons.get(personId);
    if (obj is! Map) return null;
    return Person.fromMap(Map<String, dynamic>.from(obj));
  }

  // ✅ (NEW) 사람 스냅샷
  @override
  Future<PersonSnapshotVM?> loadPersonSnapshot(String personId) async {
    final raw = local.getPersonRaw(personId);
    if (raw == null) return null;
    final m = Map<String, dynamic>.from(raw);

    final name = (m['name'] ?? '').toString();
    final org = (m['org'] ?? '').toString();
    final title = (m['title'] ?? '').toString();

    // 지역 힌트 여러 패턴 중 하나만 있어도
    final regionHint = (m['regionHint'] ??
            m['region'] ??
            m['address'] ??
            m['location'])
        ?.toString();

    // 자산 개수 추정 (ingest 때 넣어준 필드가 없으면 0)
    final assetCount = (m['assetCount'] is num)
        ? (m['assetCount'] as num).toInt()
        : 0;

    // filings (간단 버전만)
    final filingRows = local.getFilingsByPerson(personId);
    final filingVms = filingRows.isNotEmpty
        ? filingRows
            .map((r) => FilingVM.fromStub(
                  FilingStub.fromMap(Map<String, dynamic>.from(r)),
                ))
            .toList(growable: false)
        : const <FilingVM>[];

    // latestDeclaredPeriod 는 대충 최신 신고서 날짜에서 뽑아줌
    String? latestDeclaredPeriod;
    if (filingVms.isNotEmpty && filingVms.first.registeredDate != null) {
      final dt = filingVms.first.registeredDate!;
      latestDeclaredPeriod = '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
    }

    return PersonSnapshotVM(
      personId: personId,
      name: name,
      org: org.isEmpty ? null : org,
      title: title.isEmpty ? null : title,
      regionHint: regionHint,
      latestDeclaredPeriod: latestDeclaredPeriod,
      assetCount: assetCount,
      filings: filingVms,
    );
  }

  @override
  Future<List<Person>> listPersons({
    String? org,
    String? title,
    String? role,
    int limit = 200,
  }) async {
    final out = <Person>[];
    final roleQ = role?.trim();
    for (final key in local.persons.keys) {
      if (out.length >= limit) break;
      final obj = local.persons.get(key);
      if (obj is! Map) continue;
      final m = Map<String, dynamic>.from(obj);
      final p = Person.fromMap(m);

      var ok = true;
      if (org != null && org.trim().isNotEmpty) {
        if ((p.org ?? '').contains(org) == false) ok = false;
      }
      if (title != null && title.trim().isNotEmpty) {
        if ((p.title ?? '').contains(title) == false) ok = false;
      }
      if (roleQ != null && roleQ.isNotEmpty) {
        final hasInRoles =
            p.roles.any((r) => r.toLowerCase().contains(roleQ.toLowerCase()));
        final legacy = (m['role'] ?? '').toString();
        if (!hasInRoles &&
            !legacy.toLowerCase().contains(roleQ.toLowerCase())) {
          ok = false;
        }
      }
      if (ok) out.add(p);
    }
    return out;
  }

  @override
  Future<Asset?> getAssetById(String assetId) async {
    final obj = local.assets.get(assetId);
    if (obj is! Map) return null;
    final map = Map<String, dynamic>.from(obj);
    try {
      return Asset.fromMap(map);
    } catch (_) {
      return null;
    }
  }

  // ✅ (NEW) 전체 자산
  @override
  Future<List<Asset>> getAllAssets() async {
    final out = <Asset>[];
    for (final key in local.assets.keys) {
      final obj = local.assets.get(key);
      if (obj is! Map) continue;
      try {
        out.add(Asset.fromMap(Map<String, dynamic>.from(obj)));
      } catch (_) {
        // 깨진 레코드는 무시
      }
    }
    return out;
  }

  // ✅ (NEW) 전체 신고서
  @override
  Future<List<FilingVM>> getAllFilings() async {
    final out = <FilingVM>[];

    for (final key in local.filings.keys) {
      final raw = local.filings.get(key);
      if (raw is! Map) continue;

      // 1) rich 우선
      final rich = local.getRichFilingRaw(key);
      if (rich != null) {
        try {
          final stub = FilingStub.fromMap(Map<String, dynamic>.from(rich));
          out.add(FilingVM.fromStub(stub));
          continue;
        } catch (_) {
          // rich 깨지면 아래 일반으로
        }
      }

      // 2) 일반 filings
      try {
        final stub = FilingStub.fromMap(Map<String, dynamic>.from(raw));
        out.add(FilingVM.fromStub(stub));
      } catch (_) {
        // 깨진 레코드는 무시
      }
    }

    return out;
  }

  @override
  Future<List<Asset>> listAssetsByFiling(String filingId) async {
    final out = <Asset>[];
    for (final key in local.assets.keys) {
      final obj = local.assets.get(key);
      if (obj is! Map) continue;
      final m = Map<String, dynamic>.from(obj);
      if ((m['filingId'] ?? '').toString() == filingId) {
        try {
          out.add(Asset.fromMap(m));
        } catch (_) {
          // 깨진 건 skip
        }
      }
    }
    return out;
  }

  @override
  Future<List<Asset>> listAssetsByPerson(String personId) async {
    // 1) 인덱스 우선
    final idxKey = '$idxAssetByPersonPrefix$personId';
    final raw = local.indexes.get(idxKey);
    if (raw is List) {
      return raw
          .whereType<String>()
          .map((id) {
            final obj = local.assets.get(id);
            if (obj is! Map) return null;
            try {
              return Asset.fromMap(Map<String, dynamic>.from(obj));
            } catch (_) {
              return null;
            }
          })
          .whereType<Asset>()
          .toList(growable: false);
    }

    // 2) fallback: 풀스캔 (구버전 / 혼합 키 다 확인)
    final out = <Asset>[];
    for (final key in local.assets.keys) {
      final obj = local.assets.get(key);
      if (obj is! Map) continue;
      final m = Map<String, dynamic>.from(obj);

      final personIdField = (m['personId'] ?? '').toString();
      final personIdLegacy = (m['person_id'] ?? '').toString();
      final ownerId = (m['ownerId'] ?? '').toString();
      final personName = (m['personName'] ?? '').toString();

      if (personIdField == personId ||
          personIdLegacy == personId ||
          ownerId == personId ||
          (personName.isNotEmpty && personName == personId)) {
        try {
          out.add(Asset.fromMap(m));
        } catch (_) {
          // 깨진 건 skip
        }
      }
    }
    return out;
  }

  // ✅ (NEW) 인터페이스용 alias
  @override
  Future<List<Asset>> getAssetsByPerson(String personId) {
    return listAssetsByPerson(personId);
  }

  @override
  Future<Holding?> getHoldingById(String holdingId) async {
    final obj = local.holdings.get(holdingId);
    if (obj is! Map) return null;
    return Holding.fromMap(Map<String, dynamic>.from(obj));
  }

  @override
  Future<List<Holding>> listHoldingsByAsset(String assetId) async {
    // 인덱스 우선
    final idxKey = '$idxHoldByAssetPrefix$assetId';
    final raw = local.indexes.get(idxKey);
    if (raw is List) {
      return raw
          .whereType<String>()
          .map((hid) {
            final hObj = local.holdings.get(hid);
            if (hObj is! Map) return null;
            try {
              return Holding.fromMap(Map<String, dynamic>.from(hObj));
            } catch (_) {
              return null;
            }
          })
          .whereType<Holding>()
          .toList(growable: false);
    }

    // fallback
    final out = <Holding>[];
    for (final key in local.holdings.keys) {
      final obj = local.holdings.get(key);
      if (obj is! Map) continue;
      final m = Map<String, dynamic>.from(obj);
      if ((m['assetId'] ?? '').toString() == assetId) {
        try {
          out.add(Holding.fromMap(m));
        } catch (_) {
          // skip
        }
      }
    }
    return out;
  }

  @override
  Future<FilingStub?> getFilingStub(String filingId) async {
    final obj = local.filings.get(filingId);
    if (obj is! Map) return null;
    return FilingStub.fromMap(Map<String, dynamic>.from(obj));
  }

  @override
  Future<List<FilingStub>> listFilingsByPerson(String personId) async {
    // 인덱스 우선
    final rows = local.getFilingsByPerson(personId);
    if (rows.isNotEmpty) {
      return rows
          .map((m) => FilingStub.fromMap(Map<String, dynamic>.from(m)))
          .toList(growable: false);
    }

    // fallback: 풀스캔 + 리치 케이스 대응
    final out = <FilingStub>[];
    for (final key in local.filings.keys) {
      final obj = local.filings.get(key);
      if (obj is! Map) continue;
      final m = Map<String, dynamic>.from(obj);

      final pid = (m['personId'] ?? '').toString();
      final pids = (m['personIds'] is List)
          ? (m['personIds'] as List).map((e) => e.toString()).toList()
          : const <String>[];
      final firstPid = pids.isNotEmpty ? pids.first : null;

      if (pid == personId || firstPid == personId) {
        out.add(FilingStub.fromMap(m));
      }
    }
    return out;
  }

  // ✅ (NEW) VM 버전
  @override
  Future<List<FilingVM>> getFilingsByPerson(String personId) async {
    // 1) 인덱스 기반
    final rows = local.getFilingsByPerson(personId);
    if (rows.isNotEmpty) {
      return rows
          .map((m) => FilingVM.fromStub(
                FilingStub.fromMap(Map<String, dynamic>.from(m)),
              ))
          .toList(growable: false);
    }

    // 2) fallback: filings 박스 풀스캔
    final out = <FilingVM>[];
    for (final key in local.filings.keys) {
      final obj = local.filings.get(key);
      if (obj is! Map) continue;
      final m = Map<String, dynamic>.from(obj);

      final pid = (m['personId'] ?? '').toString();
      final pids = (m['personIds'] is List)
          ? (m['personIds'] as List).map((e) => e.toString()).toList()
          : const <String>[];
      final firstPid = pids.isNotEmpty ? pids.first : null;

      if (pid == personId || firstPid == personId) {
        out.add(FilingVM.fromStub(FilingStub.fromMap(m)));
      }
    }
    return out;
  }

  @override
  Future<Filing?> getFiling(String filingId) async {
    // 1) rich 먼저
    final rich = local.getRichFilingRaw(filingId);
    if (rich != null) {
      return Filing.fromMap(rich);
    }

    // 2) 일반 filings
    final raw = local.filings.get(filingId);
    if (raw is Map) {
      return Filing.fromMap(Map<String, dynamic>.from(raw));
    }

    return null;
  }

  @override
  Future<List<Filing>> listFilings({
    String? personId,
    String? assetId,
    FilingType? type,
    int limit = 100,
  }) async {
    // 1) assetId → 바로 해당 filing 찾기
    if (assetId != null && assetId.trim().isNotEmpty) {
      final aRaw = local.assets.get(assetId);
      if (aRaw is Map) {
        final a = Map<String, dynamic>.from(aRaw);
        final fId = (a['filingId'] ?? '').toString();
        if (fId.isNotEmpty) {
          final fRich = local.getRichFilingRaw(fId);
          if (fRich != null) {
            return [Filing.fromMap(Map<String, dynamic>.from(fRich))];
          }
          final fRaw = local.filings.get(fId);
          if (fRaw is Map) {
            return [Filing.fromMap(Map<String, dynamic>.from(fRaw))];
          }
          return const <Filing>[];
        }
      }
      return const <Filing>[];
    }

    // 2) personId 기준
    final out = <Filing>[];
    for (final key in local.filings.keys) {
      if (out.length >= limit) break;
      final obj = local.filings.get(key);
      if (obj is! Map) continue;
      final m = Map<String, dynamic>.from(obj);

      if (personId != null && personId.trim().isNotEmpty) {
        final singlePid = (m['personId'] ?? '').toString();
        final listPids = (m['personIds'] is List)
            ? (m['personIds'] as List).map((e) => e.toString()).toList()
            : const <String>[];
        final firstPid = listPids.isNotEmpty ? listPids.first : null;

        if (singlePid != personId && firstPid != personId) {
          continue;
        }
      }

      if (type != null) {
        final rawType = (m['type'] ?? '').toString();
        if (rawType != type.toString().split('.').last) {
          continue;
        }
      }

      out.add(Filing.fromMap(m));
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // 5. 자산 상세 VM
  // ---------------------------------------------------------------------------
  @override
  Future<AssetDetailVM?> loadAssetDetail(String assetId) async {
    final assetMapDyn = local.assets.get(assetId);
    if (assetMapDyn is! Map) return null;
    final assetMap = Map<String, dynamic>.from(assetMapDyn);

    Asset asset;
    try {
      asset = Asset.fromMap(assetMap);
    } catch (_) {
      return null;
    }

    // holdings
    final holdingRows = local.getHoldingsByAsset(assetId);
    final holdingsVm = holdingRows
        .map(
          (row) => <String, dynamic>{
            'holderName': (row['name'] ?? '').toString(),
            'shares': (row['shares'] is num)
                ? (row['shares'] as num).toInt()
                : int.tryParse('${row['shares']}') ?? 0,
            'pct': null,
            'valueKRW': null,
          },
        )
        .toList(growable: false);

    // ownerPersons
    final ownerPersonsVm = <Map<String, dynamic>>[];
    final ownerId = (assetMap['ownerId'] ?? '').toString();
    if (ownerId.isNotEmpty) {
      final pRaw = local.getPersonRaw(ownerId);
      if (pRaw != null) {
        ownerPersonsVm.add({
          'id': pRaw['id'] ?? ownerId,
          'name': pRaw['name'] ?? '',
          'org': pRaw['org'] ?? '',
          'title': pRaw['title'] ?? '',
        });
      }
    }

    // filing 메타
    Map<String, dynamic>? filingMeta;
    if (asset.filingId.isNotEmpty) {
      final filingRaw = local.getRichFilingRaw(asset.filingId) ??
          local.getFilingRaw(asset.filingId);
      if (filingRaw != null) {
        final registered =
            filingRaw['registeredDate'] ?? filingRaw['publishedAt'];
        final registeredIso = switch (registered) {
          DateTime dt => dt.toUtc().toIso8601String(),
          String s => s,
          _ => null,
        };

        String? filingPersonId;
        final p0 = filingRaw['personId'];
        if (p0 != null && p0.toString().isNotEmpty) {
          filingPersonId = p0.toString();
        } else if (filingRaw['personIds'] is List &&
            (filingRaw['personIds'] as List).isNotEmpty) {
          filingPersonId = (filingRaw['personIds'] as List).first.toString();
        }

        filingMeta = {
          'filingId': filingRaw['id']?.toString() ?? asset.filingId,
          'registeredDate': registeredIso,
          'personId': filingPersonId,
        };
      }
    }

    return AssetDetailVM(
      asset: asset,
      holdings: holdingsVm,
      ownerPersons: ownerPersonsVm,
      filingMeta: filingMeta,
    );
  }

  // ---------------------------------------------------------------------------
  // 내부 유틸
  // ---------------------------------------------------------------------------

  Future<List<TopHolding>> _buildTopHoldingsInternal({
    required String typeName,
    required int limit,
  }) async {
    final idxKey = '$idxAssetByTypePrefix$typeName';
    final idsRaw = local.indexes.get(idxKey);
    final assetIds = (idsRaw is List)
        ? idsRaw.whereType<String>().toList()
        : const <String>[];

    if (assetIds.isEmpty) {
      return const <TopHolding>[];
    }

    final byName = <String, _HoldAgg>{};

    for (final assetId in assetIds) {
      final aObj = local.assets.get(assetId);
      if (aObj is! Map) continue;
      final a = Map<String, dynamic>.from(aObj);

      // holdings 인덱스가 있는 자산
      final hIdxRaw = local.indexes.get('$idxHoldByAssetPrefix$assetId');
      final holdingIds = (hIdxRaw is List)
          ? hIdxRaw.whereType<String>().toList()
          : const <String>[];

      if (holdingIds.isNotEmpty) {
        for (final hid in holdingIds) {
          final hObj = local.holdings.get(hid);
          if (hObj is! Map) continue;
          final h = Map<String, dynamic>.from(hObj);

          final label = (h['name'] as String?)?.trim();
          if (label == null || label.isEmpty) continue;

          final agg = byName.putIfAbsent(label, () => _HoldAgg());
          agg.valuation += (a['valuation'] as int? ?? 0);
          agg.holders += 1;
        }
        continue;
      }

      // holdings 없는 자산 → 자산 정보로 그룹
      final fallbackLabel = (a['detail'] as String?)?.trim();
      if (fallbackLabel != null && fallbackLabel.isNotEmpty) {
        final agg = byName.putIfAbsent(fallbackLabel, () => _HoldAgg());
        agg.valuation += (a['valuation'] as int? ?? 0);
        agg.holders += 1;
      }
    }

    final ranked = byName.entries
        .map(
          (e) => TopHolding(
            name: e.key,
            holders: e.value.holders,
            totalValuation: e.value.valuation,
          ),
        )
        .sorted(
          (a, b) => b.totalValuation.compareTo(a.totalValuation),
        )
        .take(limit)
        .toList(growable: false);

    return ranked;
  }

  List<Map<String, dynamic>> _extractTopAssetRankingsFromAny(
    Map<String, dynamic> s,
  ) {
    final rawList = s['topAssetRankings'];
    if (rawList is List) {
      return rawList
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
    }
    return _extractTopAssetRankings(s['highestHolders']);
  }

  List<Map<String, dynamic>> _extractTopAssetRankings(dynamic highestRaw) {
    if (highestRaw is! Map) return const <Map<String, dynamic>>[];

    final holderMap = Map<String, dynamic>.from(highestRaw);
    final out = <Map<String, dynamic>>[];

    void addIfPresent(String key, String displayLabel) {
      final v = holderMap[key];
      if (v is! Map) return;
      final m = Map<String, dynamic>.from(v);
      final name = (m['name'] ?? '').toString();
      final amount = (m['amount'] is num)
          ? (m['amount'] as num).toInt()
          : int.tryParse('${m['amount']}');
      final org = (m['org'] ?? '').toString();
      final title = (m['title'] ?? '').toString();
      final extra = [org, title]
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .join(' · ');

      out.add(<String, dynamic>{
        'assetType': displayLabel,
        'topHolderName': name,
        'amount': amount ?? 0,
        'extra': extra,
      });
    }

    addIfPresent('netWorth', '순자산');
    addIfPresent('securities', '증권');
    addIfPresent('digitalAssets', '코인');
    addIfPresent('realEstate', '부동산');
    addIfPresent('movableAssets', '동산');
    addIfPresent('otherAssets', '기타');

    return out;
  }

  VehicleStatsVM _extractVehicleStats(dynamic vsRaw) {
    if (vsRaw is! Map) {
      return const VehicleStatsVM(
        totalVehicles: 0,
        totalOwners: 0,
        avgVehiclesPerOwner: 0.0,
        totalVehicleValue: 0,
        maxHolderName: '',
        maxHolderCount: 0,
        maxHolderOrgTitle: '',
        avgCarValue: 0,
        mostExpensiveCar: <String, dynamic>{},
        cheapestCar: <String, dynamic>{},
      );
    }

    final m = Map<String, dynamic>.from(vsRaw);

    int asInt(dynamic v) {
      if (v is num) return v.toInt();
      return int.tryParse('${v ?? ''}') ?? 0;
    }

    double asDouble(dynamic v) {
      if (v is num) return v.toDouble();
      return double.tryParse('${v ?? ''}') ?? 0.0;
    }

    Map<String, dynamic> asMap(dynamic v) {
      if (v is Map) return Map<String, dynamic>.from(v);
      return const <String, dynamic>{};
    }

    return VehicleStatsVM(
      totalVehicles: asInt(m['totalVehicles']),
      totalOwners: asInt(m['totalOwners']),
      avgVehiclesPerOwner: asDouble(m['avgVehiclesPerOwner']),
      totalVehicleValue: asInt(m['totalVehicleValue']),
      maxHolderName: (m['maxHolderName'] ?? '').toString(),
      maxHolderCount: asInt(m['maxHolderCount']),
      maxHolderOrgTitle: (m['maxHolderOrgTitle'] ?? '').toString(),
      avgCarValue: asInt(m['avgCarValue']),
      mostExpensiveCar: asMap(m['mostExpensiveCar']),
      cheapestCar: asMap(m['cheapestCar']),
    );
  }

  static double? _asDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    if (v is String && v.trim().isNotEmpty) {
      return double.tryParse(v.trim());
    }
    return null;
  }

  static num? _asNum(dynamic v) {
    if (v is num) return v;
    return num.tryParse(v?.toString() ?? '');
  }
}

// 내부 전용 누적기들
class _Agg {
  final double lat;
  final double lng;
  int count = 0;
  int total = 0;
  _Agg(this.lat, this.lng);
}

class _HoldAgg {
  int holders = 0;
  int valuation = 0;
}
