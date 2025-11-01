// lib/data/datasources/kw_cache_ds.dart
//
// KWCacheDataSource
//
// 역할
// ------
// - Search 결과 / 인물 상세 / 인물별 보유내역 / 인물별 자산리스트 등을
//   메모리 + Hive Box에 TTL 기반으로 캐싱한다.
// - 네트워크/디스크를 줄이고, 같은 화면 재진입 시 바로 렌더할 수 있게 한다.
//
// 사용 패턴 (중요 계약)
// --------------------
//   final cache = KWCacheDataSource(box: hive.cacheBox, config: appConfig);
//
//   // Search 예시
//   final expired = cache.isSearchExpired(q);
//   if (!expired) {
//     final cached = cache.getSearch(q);
//     if (cached != null) { ... }
//   }
//   final fresh = await repo.search(q);
//   await cache.putSearch(q, fresh);
//
//   Person / Holdings / AssetsByPerson 도 동일 패턴.
//   ==>> "isExpired 먼저 확인하고, false일 때만 get*로 신뢰한다" 가 계약.
//

import 'package:hive/hive.dart';

import '../../core/config/app_config.dart';
import '../../core/common/kw_types.dart'; // SearchHit, SearchResult
import '../../domain/entities/person.dart';
import '../../domain/entities/asset.dart';
import '../../domain/entities/equity_holding.dart';

class KWCacheDataSource {
  KWCacheDataSource({
    required Box<dynamic> box,
    required AppConfig config,
  })  : _box = box,
        _cfg = config;

  final Box<dynamic> _box;
  final AppConfig _cfg;

  // ─────────────────────────────────────────────────────────
  // Key builders
  // ─────────────────────────────────────────────────────────
  String _kSearch(String q) => 'search::${_norm(q)}';
  String _kPerson(String id) => 'person::$id';
  String _kHoldingsByPerson(String id) => 'holdings_by_person::$id';
  String _kAssetsByPerson(String id) => 'assets_by_person::$id';

  String _mSearch(String q) => 'meta::search::${_norm(q)}';
  String _mPerson(String id) => 'meta::person::$id';
  String _mHoldingsByPerson(String id) => 'meta::holdings_by_person::$id';
  String _mAssetsByPerson(String id) => 'meta::assets_by_person::$id';

  int _nowMs() => DateTime.now().toUtc().millisecondsSinceEpoch;
  String _norm(String q) =>
      q.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  // ─────────────────────────────────────────────────────────
  // In-memory hot cache
  // ─────────────────────────────────────────────────────────
  final Map<String, SearchResult> _memSearch = {};
  final Map<String, Person> _memPerson = {};
  final Map<String, List<Holding>> _memHoldings = {};
  final Map<String, List<Asset>> _memAssetsByPerson = {};

  // ─────────────────────────────────────────────────────────
  // TTL helpers
  // ─────────────────────────────────────────────────────────

  /// metaKey(예: meta::search::<q>)에 lastUpdatedMs가 있고
  /// 그게 ttl을 넘겼는지 검사.
  ///
  /// true  => 만료 (fresh 필요)
  /// false => 아직 유효
  bool _expired(String metaKey, Duration ttl) {
    final raw = _box.get(metaKey);
    if (raw is! Map) {
      // 메타가 없거나 형식이 이상하면 그냥 만료로 본다.
      return true;
    }
    final last = (raw['lastUpdatedMs'] as int?) ?? 0;
    return (_nowMs() - last) > ttl.inMilliseconds;
  }

  /// put*() 시점에 메타 갱신
  Future<void> _touch(
    String metaKey,
    Duration ttl, {
    Map<String, dynamic>? extra,
  }) async {
    final prev = _box.get(metaKey);
    final meta = <String, dynamic>{};
    if (prev is Map) {
      meta.addAll(Map<String, dynamic>.from(prev));
    }
    meta['lastUpdatedMs'] = _nowMs();
    meta['ttlMs'] = ttl.inMilliseconds;
    if (extra != null) {
      meta.addAll(extra);
    }
    await _box.put(metaKey, meta);
  }

  // ─────────────────────────────────────────────────────────
  // SEARCH RESULT CACHE
  // ─────────────────────────────────────────────────────────

  bool isSearchExpired(String query) =>
      _expired(_mSearch(query), _cfg.ttlSearch);

  SearchResult? getSearch(String query) {
    final key = _kSearch(query);

    // 1) 메모리 우선
    final mem = _memSearch[key];
    if (mem != null) return mem;

    // 2) Hive Box
    final raw = _box.get(key);
    if (raw is! Map) return null;
    try {
      final persons = _decodeHits(raw['persons']);
      final assets = _decodeHits(raw['assets']);
      final holds = _decodeHits(raw['holdings']);

      final res = SearchResult(
        persons: persons,
        assets: assets,
        holdings: holds,
      );

      _memSearch[key] = res;
      return res;
    } catch (_) {
      return null;
    }
  }

  Future<void> putSearch(String query, SearchResult result) async {
    final key = _kSearch(query);

    final map = {
      'persons': _encodeHits(result.persons),
      'assets': _encodeHits(result.assets),
      'holdings': _encodeHits(result.holdings),
    };

    await _box.put(key, map);
    await _touch(_mSearch(query), _cfg.ttlSearch);
    _memSearch[key] = result;
  }

  // helper: 직렬화용
  List<Map<String, dynamic>> _encodeHits(List<SearchHit> hits) {
    return hits
        .map(
          (h) => {
            'kind': h.kind,
            'id': h.id,
            'title': h.title,
            'subtitle': h.subtitle,
          },
        )
        .toList(growable: false);
  }

  // helper: 역직렬화용
  List<SearchHit> _decodeHits(dynamic v) {
    if (v is! List) return const <SearchHit>[];
    return v
        .whereType<Map>()
        .map(
          (m) => SearchHit(
            kind: (m['kind'] ?? '').toString(),
            id: (m['id'] ?? '').toString(),
            title: (m['title'] ?? '').toString(),
            subtitle: (m['subtitle'] ?? '').toString(),
          ),
        )
        .toList(growable: false);
  }

  // ─────────────────────────────────────────────────────────
  // PERSON CACHE
  // ─────────────────────────────────────────────────────────

  bool isPersonExpired(String id) => _expired(_mPerson(id), _cfg.ttlPerson);

  Person? getPerson(String id) {
    final mem = _memPerson[id];
    if (mem != null) return mem;

    final raw = _box.get(_kPerson(id));
    if (raw is! Map) return null;

    try {
      final p = Person.fromMap(Map<String, dynamic>.from(raw));
      _memPerson[id] = p;
      return p;
    } catch (_) {
      return null;
    }
  }

  Future<void> putPerson(Person p) async {
    await _box.put(_kPerson(p.id), p.toMap());
    await _touch(_mPerson(p.id), _cfg.ttlPerson);
    _memPerson[p.id] = p;
  }

  // ─────────────────────────────────────────────────────────
  // HOLDINGS BY PERSON CACHE
  // ─────────────────────────────────────────────────────────

  bool isHoldingsExpired(String personId) =>
      _expired(_mHoldingsByPerson(personId), _cfg.ttlHolding);

  List<Holding>? getHoldingsByPerson(String personId) {
    final mem = _memHoldings[personId];
    if (mem != null) return mem;

    final raw = _box.get(_kHoldingsByPerson(personId));
    if (raw is! List) return null;

    try {
      final list = raw
          .whereType<Map>()
          .map(
            (e) => Holding.fromMap(Map<String, dynamic>.from(e)),
          )
          .toList(growable: false);
      _memHoldings[personId] = list;
      return list;
    } catch (_) {
      return null;
    }
  }

  Future<void> putHoldingsByPerson(
    String personId,
    List<Holding> list,
  ) async {
    await _box.put(
      _kHoldingsByPerson(personId),
      list.map((e) => e.toMap()).toList(growable: false),
    );
    await _touch(_mHoldingsByPerson(personId), _cfg.ttlHolding);
    _memHoldings[personId] = list;
  }

  // ─────────────────────────────────────────────────────────
  // ASSETS BY PERSON CACHE
  // ─────────────────────────────────────────────────────────

  bool isAssetsByPersonExpired(String personId) =>
      _expired(_mAssetsByPerson(personId), _cfg.ttlHolding);

  List<Asset>? getAssetsByPerson(String personId) {
    // 1) 메모리 우선
    final mem = _memAssetsByPerson[personId];
    if (mem != null) return mem;

    // 2) Hive
    final raw = _box.get(_kAssetsByPerson(personId));
    if (raw is! List) return null;

    // ✅ 여기서부터가 이번에 말한 "구세대 shape 방어" 구간
    final out = <Asset>[];
    for (final item in raw) {
      if (item is! Map) continue;
      try {
        final a = Asset.fromMap(Map<String, dynamic>.from(item));
        out.add(a);
      } catch (_) {
        // 옛날 캐시라서 필드가 없거나, 도메인에 새 필드가 생겨서
        // 여기서 터질 때는 그냥 skip 한다. (캐시니까 괜찮음)
        continue;
      }
    }

    if (out.isEmpty) {
      // 전부 깨져 있으면 null 리턴해서 상위에서 fresh로 가게 한다.
      return null;
    }

    _memAssetsByPerson[personId] = out;
    return out;
  }

  Future<void> putAssetsByPerson(String personId, List<Asset> list) async {
    await _box.put(
      _kAssetsByPerson(personId),
      list.map((e) => e.toMap()).toList(growable: false),
    );
    await _touch(_mAssetsByPerson(personId), _cfg.ttlHolding);
    _memAssetsByPerson[personId] = list;
  }

  // ─────────────────────────────────────────────────────────
  // INVALIDATION / STATS
  // ─────────────────────────────────────────────────────────

  /// 검색 캐시 무효화.
  /// query == null이면 전체 search 관련 키(meta 포함)를 삭제.
  Future<void> invalidateSearch([String? query]) async {
    if (query == null) {
      final keys = _box.keys
          .whereType<String>()
          .where(
            (k) =>
                k.startsWith('search::') || k.startsWith('meta::search::'),
          )
          .toList();
      if (keys.isNotEmpty) {
        await _box.deleteAll(keys);
      }
      _memSearch.clear();
      return;
    }

    final k = _kSearch(query);
    final m = _mSearch(query);
    await _box.deleteAll([k, m]);
    _memSearch.remove(k);
  }

  Future<void> invalidatePerson(String id) async {
    await _box.deleteAll([_kPerson(id), _mPerson(id)]);
    _memPerson.remove(id);
  }

  Future<void> invalidateHoldingsByPerson(String personId) async {
    await _box.deleteAll([
      _kHoldingsByPerson(personId),
      _mHoldingsByPerson(personId),
    ]);
    _memHoldings.remove(personId);
  }

  Future<void> invalidateAssetsByPerson(String personId) async {
    await _box.deleteAll([
      _kAssetsByPerson(personId),
      _mAssetsByPerson(personId),
    ]);
    _memAssetsByPerson.remove(personId);
  }

  /// 디버그/진단용 스냅샷
  Map<String, dynamic> stats() => {
        'boxLen': _box.length,
        'mem': {
          'search': _memSearch.length,
          'person': _memPerson.length,
          'holdings': _memHoldings.length,
          'assetsByPerson': _memAssetsByPerson.length,
        },
        'ttlMinutes': {
          'search': _cfg.ttlSearch.inMinutes,
          'person': _cfg.ttlPerson.inMinutes,
          'holding': _cfg.ttlHolding.inMinutes,
        },
      };
}
