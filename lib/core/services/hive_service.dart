// lib/core/services/hive_service.dart
//
// HiveService
// - 전역 Hive 관리 (싱글톤)
// - 공용 Box(openBox) + K-Whale 전용 Box(openKWhaleBoxes)
// - TTL 캐시 / PM 네임스페이스 유틸
//
// 변경 포인트 (2025-10-30):
// - K-Whale 전용 리치 신고서 박스 추가: kw_rich_filings
//   → 옵션 박스라서 없다고 해서 전체가 깨지지 않도록 nullable 처리
//   → openKWhaleBoxes()에서 한 번에 같이 연다
//   → clear/close/debug 시에도 있으면만 처리
//
// 사용 패턴:
//   final hive = HiveService();
//   await hive.init();
//   await hive.openKWhaleBoxes();
//   ...
//

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../utils/logger.dart';

class HiveService {
  // ───────────────────────────────────────────────────────────
  // 싱글톤
  // ───────────────────────────────────────────────────────────
  HiveService._();
  static final HiveService _instance = HiveService._();
  factory HiveService() => _instance;

  // ───────────────────────────────────────────────────────────
  // 공용 Box 이름
  // ───────────────────────────────────────────────────────────
  static const String _watchlistBoxName   = 'watchlist';
  static const String _settingsBoxName    = 'settings';
  static const String _preferencesBoxName = 'preferences';
  static const String _cacheBoxName       = 'cache';

  // PM namespaced cache keys / prefixes
  static const String _pmPrefix         = 'pm:';          // 네임스페이스 prefix
  static const String _pmPageKey        = 'pm:page:';     // 실제 키는 'pm:page:<n>'
  static const String _pmLastFetchedKey = 'pm:lastFetched';

  // TTL record field names (cacheBox에 넣는 Map 구조)
  static const String _fExp = '__exp'; // epoch ms (int)
  static const String _fVal = 'v';     // actual value

  // ───────────────────────────────────────────────────────────
  // 공용 Box 인스턴스
  // ───────────────────────────────────────────────────────────
  late final Box<String>  _watchlistBox;
  late final Box<dynamic> _settingsBox;
  late final Box<dynamic> _preferencesBox;
  late final Box<dynamic> _cacheBox;

  // ───────────────────────────────────────────────────────────
  // K-Whale Box 이름/인스턴스
  // ───────────────────────────────────────────────────────────
  static const String kwPersonsBoxName    = 'kw_persons';
  static const String kwFilingsBoxName    = 'kw_filings';
  static const String kwAssetsBoxName     = 'kw_assets';
  static const String kwHoldingsBoxName   = 'kw_holdings';
  static const String kwGeoBoxName        = 'kw_geo';
  static const String kwStatsBoxName      = 'kw_stats';
  static const String kwIndexesBoxName    = 'kw_indexes';
  // NEW: 리치 신고서/뉴스/첨부용 선택 박스
  static const String kwRichFilingsBoxName = 'kw_rich_filings';

  Box<Map>?     _kwPersons;
  Box<Map>?     _kwFilings;
  Box<Map>?     _kwAssets;
  Box<Map>?     _kwHoldings;
  Box<Map>?     _kwGeo;
  Box<dynamic>? _kwStats;       // latest snapshot Map 저장
  Box<dynamic>? _kwIndexes;     // 인덱스: key -> List<String> (set-like)
  Box<Map>?     _kwRichFilings; // 선택: 리치 신고서(있으면 사용)

  /// 주요 박스는 다 열렸는지
  /// (richFilings는 옵션이라서 여기엔 안 넣는다)
  bool get kwOpened =>
      _kwPersons?.isOpen == true &&
      _kwFilings?.isOpen == true &&
      _kwAssets?.isOpen == true &&
      _kwHoldings?.isOpen == true &&
      _kwGeo?.isOpen == true &&
      _kwStats?.isOpen == true &&
      _kwIndexes?.isOpen == true;

  // ───────────────────────────────────────────────────────────
  // 상태
  // ───────────────────────────────────────────────────────────
  bool _initialized = false;
  Future<void>? _initFuture;

  bool get isInitialized => _initialized;

  // ───────────────────────────────────────────────────────────
  // 내부 헬퍼: init 여부 확인
  // ───────────────────────────────────────────────────────────
  void _checkInitialized(String operation) {
    if (!_initialized) {
      throw StateError(
        'HiveService not initialized. Call init() before using $operation.',
      );
    }
  }

  // ───────────────────────────────────────────────────────────
  // 안전 Getter
  // ───────────────────────────────────────────────────────────
  Box<String>  get watchlistBox   { _checkInitialized('watchlistBox');   return _watchlistBox; }
  Box<dynamic> get settingsBox    { _checkInitialized('settingsBox');    return _settingsBox; }
  Box<dynamic> get preferencesBox { _checkInitialized('preferencesBox'); return _preferencesBox; }
  Box<dynamic> get cacheBox       { _checkInitialized('cacheBox');       return _cacheBox; }

  // K-Whale 안전 Getter
  Box<Map>     get kwPersonsBox     { _checkInitialized('kwPersonsBox');     return _kwPersons!; }
  Box<Map>     get kwFilingsBox     { _checkInitialized('kwFilingsBox');     return _kwFilings!; }
  Box<Map>     get kwAssetsBox      { _checkInitialized('kwAssetsBox');      return _kwAssets!; }
  Box<Map>     get kwHoldingsBox    { _checkInitialized('kwHoldingsBox');    return _kwHoldings!; }
  Box<Map>     get kwGeoBox         { _checkInitialized('kwGeoBox');         return _kwGeo!; }
  Box<dynamic> get kwStatsBox       { _checkInitialized('kwStatsBox');       return _kwStats!; }
  Box<dynamic> get kwIndexesBox     { _checkInitialized('kwIndexesBox');     return _kwIndexes!; }
  // richFilings는 옵션이라서 있을 때만 호출해야 한다
  Box<Map>     get kwRichFilingsBox { _checkInitialized('kwRichFilingsBox'); return _kwRichFilings!; }

  // ───────────────────────────────────────────────────────────
  // 초기화
  // ───────────────────────────────────────────────────────────
  Future<void> init() async {
    if (_initialized) {
      log.i('[HiveService] Already initialized, skipping');
      return;
    }
    if (_initFuture != null) {
      log.d('[HiveService] Init in progress, waiting…');
      await _initFuture!;
      return;
    }

    _initFuture = _doInit();
    await _initFuture!;
  }

  Future<void> _doInit() async {
    try {
      log.i('[HiveService] Initialization started');
      await Hive.initFlutter();
      log.i('[HiveService] Hive.initFlutter() completed');

      // compaction 전략
      bool Function(int entries, int deleted) compact = (entries, deleted) {
        if (entries < 500) return false;
        return deleted > 1000 && (deleted / entries) > 0.20;
      };

      _watchlistBox   = await Hive.openBox<String>(_watchlistBoxName,    compactionStrategy: compact);
      _settingsBox    = await Hive.openBox<dynamic>(_settingsBoxName,    compactionStrategy: compact);
      _preferencesBox = await Hive.openBox<dynamic>(_preferencesBoxName, compactionStrategy: compact);
      _cacheBox       = await Hive.openBox<dynamic>(_cacheBoxName,       compactionStrategy: compact);

      _initialized = true;
      log.i('[HiveService] ✅ Initialized');
      logStatus();
    } catch (e, st) {
      log.e('[HiveService] ❌ Init failed', e, st);
      _initialized = false;
      rethrow;
    } finally {
      _initFuture = null;
    }
  }

  // ───────────────────────────────────────────────────────────
  // K-Whale 전용: 박스 오픈/정리
  // ───────────────────────────────────────────────────────────
  Future<void> openKWhaleBoxes() async {
    _checkInitialized('openKWhaleBoxes');

    if (kwOpened) {
      // 선택 박스만 안 열린 경우도 있으니 한 번 더 시도
      if (_kwRichFilings == null || _kwRichFilings?.isOpen != true) {
        await _openKWhaleRichBoxIfExists();
      }
      log.d('[HiveService] K-Whale boxes already open');
      return;
    }

    // K-Whale 데이터 박스는 꽤 커질 수 있어서 compaction 기준을 더 공격적으로
    bool Function(int entries, int deleted) compactHeavy =
        (entries, deleted) =>
            entries >= 2000 &&
            deleted > 2000 &&
            (deleted / entries) > 0.25;

    _kwPersons  = await Hive.openBox<Map>(kwPersonsBoxName,     compactionStrategy: compactHeavy);
    _kwFilings  = await Hive.openBox<Map>(kwFilingsBoxName,     compactionStrategy: compactHeavy);
    _kwAssets   = await Hive.openBox<Map>(kwAssetsBoxName,      compactionStrategy: compactHeavy);
    _kwHoldings = await Hive.openBox<Map>(kwHoldingsBoxName,    compactionStrategy: compactHeavy);
    _kwGeo      = await Hive.openBox<Map>(kwGeoBoxName,         compactionStrategy: compactHeavy);
    _kwStats    = await Hive.openBox<dynamic>(kwStatsBoxName,   compactionStrategy: compactHeavy);
    _kwIndexes  = await Hive.openBox<dynamic>(kwIndexesBoxName, compactionStrategy: compactHeavy);

    // 선택 rich 박스 열기 (없으면 무시)
    await _openKWhaleRichBoxIfExists(compactStrategy: compactHeavy);

    log.i(
      '[HiveService] ✅ K-Whale boxes opened '
      '(persons=${_kwPersons!.length}, filings=${_kwFilings!.length}, assets=${_kwAssets!.length}, '
      'holdings=${_kwHoldings!.length}, geo=${_kwGeo!.length}, stats=${_kwStats!.length}, '
      'indexes=${_kwIndexes!.length}, rich=${_kwRichFilings?.length ?? 0})',
    );
  }

  Future<void> _openKWhaleRichBoxIfExists({
    bool Function(int entries, int deleted)? compactStrategy,
  }) async {
    try {
      // null 이면 기본 전략으로 대체
      final strategy = compactStrategy ??
          (int entries, int deleted) {
            // K-Whale 데이터는 커질 수 있으니까 좀 공격적으로
            if (entries < 2000) return false;
            return deleted > 2000 && (deleted / entries) > 0.25;
          };

      _kwRichFilings = await Hive.openBox<Map>(
        kwRichFilingsBoxName,
        compactionStrategy: strategy,
      );

      log.d(
        '[HiveService] ✅ kw_rich_filings opened '
        '(${_kwRichFilings!.length})',
      );
    } catch (e) {
      // 없거나 생성 안 되면 그냥 옵션으로 스킵
      log.w(
        '[HiveService] kw_rich_filings not opened (optional), reason=$e',
      );
      _kwRichFilings = null;
    }
  }

  Future<void> closeKWhaleBoxes() async {
    if (_kwPersons?.isOpen == true)     await _kwPersons!.close();
    if (_kwFilings?.isOpen == true)     await _kwFilings!.close();
    if (_kwAssets?.isOpen == true)      await _kwAssets!.close();
    if (_kwHoldings?.isOpen == true)    await _kwHoldings!.close();
    if (_kwGeo?.isOpen == true)         await _kwGeo!.close();
    if (_kwStats?.isOpen == true)       await _kwStats!.close();
    if (_kwIndexes?.isOpen == true)     await _kwIndexes!.close();
    if (_kwRichFilings?.isOpen == true) await _kwRichFilings!.close();

    _kwPersons      = null;
    _kwFilings      = null;
    _kwAssets       = null;
    _kwHoldings     = null;
    _kwGeo          = null;
    _kwStats        = null;
    _kwIndexes      = null;
    _kwRichFilings  = null;

    log.i('[HiveService] ✅ K-Whale boxes closed');
  }

  Future<void> clearKWhaleAll() async {
    _checkInitialized('clearKWhaleAll');

    if (!kwOpened) {
      await openKWhaleBoxes();
    }

    await Future.wait([
      _kwPersons!.clear(),
      _kwFilings!.clear(),
      _kwAssets!.clear(),
      _kwHoldings!.clear(),
      _kwGeo!.clear(),
      _kwStats!.clear(),
      _kwIndexes!.clear(),
      if (_kwRichFilings != null) _kwRichFilings!.clear(),
    ]);

    log.i('[HiveService] 🧹 K-Whale all cleared (incl. rich=${_kwRichFilings != null})');
  }

  Map<String, Object> kWhaleDebugInfo() {
    return {
      'opened': kwOpened,
      'persons':       _kwPersons?.length ?? -1,
      'filings':       _kwFilings?.length ?? -1,
      'assets':        _kwAssets?.length ?? -1,
      'holdings':      _kwHoldings?.length ?? -1,
      'geo':           _kwGeo?.length ?? -1,
      'stats':         _kwStats?.length ?? -1,
      'indexes':       _kwIndexes?.length ?? -1,
      'rich_filings':  _kwRichFilings?.length ?? 0,
      'rich_open':     _kwRichFilings?.isOpen == true,
    };
  }

  // ───────────────────────────────────────────────────────────
  // Watchlist
  // ───────────────────────────────────────────────────────────
  Future<void> addToWatchlist(String ticker) async {
    _checkInitialized('addToWatchlist');
    final key = ticker.toUpperCase();
    if (_watchlistBox.containsKey(key)) return;
    await _watchlistBox.put(key, key);
    log.i('[HiveService] Watchlist + $key');
  }

  Future<void> removeFromWatchlist(String ticker) async {
    _checkInitialized('removeFromWatchlist');
    final key = ticker.toUpperCase();
    await _watchlistBox.delete(key);
    log.i('[HiveService] Watchlist - $key');
  }

  List<String> getWatchlist() {
    _checkInitialized('getWatchlist');
    return _watchlistBox.values.toList()..sort();
  }

  bool isInWatchlist(String ticker) {
    _checkInitialized('isInWatchlist');
    return _watchlistBox.containsKey(ticker.toUpperCase());
  }

  Future<void> clearWatchlist() async {
    _checkInitialized('clearWatchlist');
    await _watchlistBox.clear();
  }

  int get watchlistCount => _initialized ? _watchlistBox.length : 0;

  // ───────────────────────────────────────────────────────────
  // Settings / Preferences
  // ───────────────────────────────────────────────────────────
  Future<void> putSetting(String key, dynamic value) async {
    _checkInitialized('putSetting');
    await _settingsBox.put(key, value);
  }

  T? getSetting<T>(String key, {T? defaultValue}) {
    _checkInitialized('getSetting');
    return _settingsBox.get(key, defaultValue: defaultValue) as T?;
  }

  Future<void> removeSetting(String key) async {
    _checkInitialized('removeSetting');
    await _settingsBox.delete(key);
  }

  Map<String, dynamic> getAllSettings() {
    _checkInitialized('getAllSettings');
    return Map<String, dynamic>.from(_settingsBox.toMap());
  }

  Future<void> clearSettings() async {
    _checkInitialized('clearSettings');
    await _settingsBox.clear();
  }

  int get settingsCount => _initialized ? _settingsBox.length : 0;

  Future<void> putPreference(String key, dynamic value) async {
    _checkInitialized('putPreference');
    await _preferencesBox.put(key, value);
  }

  T? getPreference<T>(String key, {T? defaultValue}) {
    _checkInitialized('getPreference');
    return _preferencesBox.get(key, defaultValue: defaultValue) as T?;
  }

  Future<void> removePreference(String key) async {
    _checkInitialized('removePreference');
    await _preferencesBox.delete(key);
  }

  Map<String, dynamic> getAllPreferences() {
    _checkInitialized('getAllPreferences');
    return Map<String, dynamic>.from(_preferencesBox.toMap());
  }

  Future<void> clearPreferences() async {
    _checkInitialized('clearPreferences');
    await _preferencesBox.clear();
  }

  int get preferencesCount => _initialized ? _preferencesBox.length : 0;

  // ───────────────────────────────────────────────────────────
  // Generic Cache (non-TTL)
  // ───────────────────────────────────────────────────────────
  Future<void> putCache(String key, dynamic value) async {
    _checkInitialized('putCache');
    await _cacheBox.put(key, value);
  }

  T? getCache<T>(String key, {T? defaultValue}) {
    _checkInitialized('getCache');
    return _cacheBox.get(key, defaultValue: defaultValue) as T?;
  }

  Future<void> removeCache(String key) async {
    _checkInitialized('removeCache');
    await _cacheBox.delete(key);
  }

  Future<void> clearCache() async {
    _checkInitialized('clearCache');
    await _cacheBox.clear();
  }

  int get cacheCount => _initialized ? _cacheBox.length : 0;

  // ───────────────────────────────────────────────────────────
  // TTL Cache
  // ───────────────────────────────────────────────────────────
  Future<void> putCacheWithTTL(
    String key,
    dynamic value, {
    required Duration ttl,
  }) async {
    _checkInitialized('putCacheWithTTL');
    final expMs = DateTime.now().add(ttl).millisecondsSinceEpoch;

    await _cacheBox.put(
      key,
      <String, dynamic>{
        _fExp: expMs,
        _fVal: value,
      },
    );
  }

  T? getCacheIfFresh<T>(String key) {
    _checkInitialized('getCacheIfFresh');

    final obj = _cacheBox.get(key);
    if (obj == null) return null;

    if (obj is Map && obj.containsKey(_fExp) && obj.containsKey(_fVal)) {
      final exp = (obj[_fExp] as num?)?.toInt() ?? 0;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (nowMs <= exp) {
        return obj[_fVal] as T?;
      }
      // expired → 즉시 제거
      _cacheBox.delete(key);
      return null;
    }

    // TTL 래핑 안 된 값은 그냥 즉시 반환
    return obj as T?;
  }

  bool isFreshCache(String key) {
    _checkInitialized('isFreshCache');

    final obj = _cacheBox.get(key);
    if (obj == null) return false;
    if (obj is! Map) return true;

    final exp = (obj[_fExp] as num?)?.toInt() ?? 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return nowMs <= exp;
  }

  Future<int> cleanupExpiredCache({int max = 500}) async {
    _checkInitialized('cleanupExpiredCache');

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    int removed = 0;

    for (final key in List.of(_cacheBox.keys)) {
      if (removed >= max) break;

      final v = _cacheBox.get(key);
      if (v is Map && v.containsKey(_fExp)) {
        final exp = (v[_fExp] as num?)?.toInt() ?? 0;
        if (nowMs > exp) {
          try {
            await _cacheBox.delete(key);
            removed++;
          } catch (_) {
            // single-key delete 실패는 무시
          }
        }
      }
    }

    if (removed > 0) {
      log.d('[HiveService] cleanupExpiredCache removed=$removed');
    }
    return removed;
  }

  // ───────────────────────────────────────────────────────────
  // PM Namespaced Cache
  // ───────────────────────────────────────────────────────────
  Future<void> pmPutPage({
    required int page,
    required dynamic value,
    required Duration ttl,
  }) async {
    await putCacheWithTTL('$_pmPageKey$page', value, ttl: ttl);
  }

  T? pmGetPageIfFresh<T>(int page) {
    return getCacheIfFresh<T>('$_pmPageKey$page');
  }

  Future<void> pmWarmPages({
    required int pages,
    required List<dynamic> values,
    required Duration ttl,
  }) async {
    assert(pages == values.length && pages > 0);
    for (int i = 0; i < pages; i++) {
      await pmPutPage(page: i + 1, value: values[i], ttl: ttl);
    }
  }

  Future<void> pmSetLastFetched(DateTime ts) async {
    await putCache(_pmLastFetchedKey, ts.millisecondsSinceEpoch);
  }

  DateTime? pmGetLastFetched() {
    final ms = getCache<int>(_pmLastFetchedKey);
    if (ms == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> clearPmCache() async {
    _checkInitialized('clearPmCache');

    final keys = _cacheBox.keys
        .whereType<String>()
        .where((k) => k.startsWith(_pmPrefix))
        .toList();

    for (final k in keys) {
      await _cacheBox.delete(k);
    }

    log.i('[HiveService] PM cache cleared (${keys.length} keys)');
  }

  Map<String, dynamic> getPmCacheStats() {
    _checkInitialized('getPmCacheStats');

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    int total = 0;
    int fresh = 0;
    int expired = 0;

    for (final entry in _cacheBox.toMap().entries) {
      final key = entry.key;
      if (key is! String || !key.startsWith(_pmPrefix)) continue;

      total++;
      final val = entry.value;

      if (val is Map && val.containsKey(_fExp)) {
        final expMs = (val[_fExp] as num?)?.toInt() ?? 0;
        if (expMs >= nowMs) {
          fresh++;
        } else {
          expired++;
        }
      } else {
        fresh++;
      }
    }

    return {
      'total': total,
      'fresh': fresh,
      'expired': expired,
      'lastFetched': pmGetLastFetched()?.toIso8601String(),
    };
  }

  // ───────────────────────────────────────────────────────────
  // Diagnostics / Maintenance
  // ───────────────────────────────────────────────────────────
  Future<void> clearAllData() async {
    _checkInitialized('clearAllData');
    await Future.wait([
      _settingsBox.clear(),
      _preferencesBox.clear(),
      _cacheBox.clear(),
    ]);
    log.w('[HiveService] Cleared settings/preferences/cache');
  }

  Future<void> clearEverything() async {
    _checkInitialized('clearEverything');
    await Future.wait([
      _watchlistBox.clear(),
      _settingsBox.clear(),
      _preferencesBox.clear(),
      _cacheBox.clear(),
    ]);
    log.w('[HiveService] Cleared watchlist too');
  }

  Map<String, Object> get debugInfo => {
        'initialized': _initialized,
        'init_in_progress': _initFuture != null,
        'watchlist': {
          'name': _watchlistBoxName,
          'open': _initialized ? _watchlistBox.isOpen : false,
          'length': watchlistCount,
        },
        'settings': {
          'name': _settingsBoxName,
          'open': _initialized ? _settingsBox.isOpen : false,
          'length': settingsCount,
        },
        'preferences': {
          'name': _preferencesBoxName,
          'open': _initialized ? _preferencesBox.isOpen : false,
          'length': preferencesCount,
        },
        'cache': {
          'name': _cacheBoxName,
          'open': _initialized ? _cacheBox.isOpen : false,
          'length': cacheCount,
        },
        'kwhale': kWhaleDebugInfo(),
      };

  Map<String, dynamic> getDataSummary() {
    if (!_initialized) {
      return {'error': 'not_initialized'};
    }

    return {
      'watchlist': {
        'total': watchlistCount,
        'tickers': getWatchlist(),
      },
      'settings': {
        'total': settingsCount,
        'keys': _settingsBox.keys.toList(),
      },
      'preferences': {
        'total': preferencesCount,
        'keys': _preferencesBox.keys.toList(),
      },
      'cache': {
        'total': cacheCount,
        'keys_sample': _cacheBox.keys.take(5).toList(),
      },
      'pm_cache': getPmCacheStats(),
      'kwhale': kWhaleDebugInfo(),
      'timestamp': DateTime.now().toIso8601String(),
    };
  }

  void logStatus() {
    if (!_initialized) {
      log.w('[HiveService] Not initialized');
      return;
    }

    final pmStats = getPmCacheStats();

    log.d('[HiveService] ===== Status =====');
    log.d('  ⭐ Watchlist: $watchlistCount');
    log.d('  ⚙️  Settings: $settingsCount');
    log.d('  🎯 Preferences: $preferencesCount');
    log.d('  💾 Cache: $cacheCount');
    log.d(
      '  🧩 PM Cache: total=${pmStats['total']} '
      'fresh=${pmStats['fresh']} expired=${pmStats['expired']} '
      'lastFetched=${pmStats['lastFetched']}',
    );
    log.d('  🐳 K-Whale: ${kWhaleDebugInfo()}');
  }

  void logBoxDetails() {
    if (!_initialized) {
      log.w('[HiveService] Cannot log box details - not initialized');
      return;
    }

    log.d('[HiveService] Box Details:');
    log.d('  Watchlist: ${getWatchlist()}');
    log.d('  Settings keys: ${_settingsBox.keys.toList()}');
    log.d('  Preferences keys: ${_preferencesBox.keys.toList()}');
    log.d('  Cache keys sample: ${_cacheBox.keys.take(20).toList()}');

    if (kwOpened) {
      log.d(
        '  KW persons:${_kwPersons!.length}, '
        'filings:${_kwFilings!.length}, '
        'assets:${_kwAssets!.length}',
      );
      log.d(
        '  KW holdings:${_kwHoldings!.length}, '
        'geo:${_kwGeo!.length}, '
        'stats:${_kwStats!.length}, '
        'indexes:${_kwIndexes!.length}, '
        'rich:${_kwRichFilings?.length ?? 0}',
      );
    }
  }

  // ───────────────────────────────────────────────────────────
  // 리소스 정리
  // ───────────────────────────────────────────────────────────
  Future<void> dispose() async {
    if (!kDebugMode) {
      log.d('[HiveService] Dispose skipped in production');
      return;
    }

    if (!_initialized) {
      log.d('[HiveService] Not initialized, skip dispose');
      return;
    }

    try {
      log.i('[HiveService] Dispose started');

      // K-Whale 박스 닫기
      if (kwOpened || _kwRichFilings?.isOpen == true) {
        await closeKWhaleBoxes();
      }

      // 기본 박스 닫기
      if (_watchlistBox.isOpen)   await _watchlistBox.close();
      if (_settingsBox.isOpen)    await _settingsBox.close();
      if (_preferencesBox.isOpen) await _preferencesBox.close();
      if (_cacheBox.isOpen)       await _cacheBox.close();

      await Hive.close();
      log.i('[HiveService] ✅ All boxes closed');
    } catch (e, st) {
      log.e('[HiveService] ❌ Dispose failed', e, st);
    } finally {
      _initialized = false;
      _initFuture = null;
    }
  }
}
