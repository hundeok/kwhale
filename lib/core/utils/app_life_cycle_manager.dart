// lib/core/utils/app_life_cycle_manager.dart
//
// AppLifecycleManager (KWhale)
//
// 역할:
// - 앱 생명주기(포그라운드/백그라운드) 감시
// - HiveService 준비 보장 + TTL 캐시 주기 정리 루프
// - resume/pause 시그널을 SignalBus로 브로드캐스트
// - 오래 백그라운드였다가 돌아오면 "신선 데이터 다시 받아라" 힌트, 짧으면 "캐시로 빨리 그려라" 힌트
//
// 안정화 포인트:
// - initialize() 멱등. 동시에 여러 번 호출돼도 _initFuture 재사용.
//   dispose() 이후 initialize()는 그냥 no-op (테스트/Hot Reload 등에서 안전).
// - _ensureHive() 멱등. main()에서 이미 init/openKWhaleBoxes() 해놨든 안 해놨든 안전.
// - TTL cleanup loop 중복 루프 방지 (기존 타이머 cancel 후 재시작).
// - didChangeAppLifecycleState()에서 resume 이벤트 디바운스.
// - dispose()는 재호출해도 안전. debug 빌드에서만 HiveService 실제 close.
//
// 사용 계약:
// - ProviderScope 루트에서 appLifecycleManagerProvider 한 번만 생성된다는 가정.
// - ref.read(appLifecycleManagerProvider).initialize()는 부트스트랩 화면(KWBootstrapPage)에서 첫 프레임 직전에 한 번 호출.

import 'dart:async';
// 웹 빌드 고려: Platform.* 접근은 try/catch로 감싸고, kIsWeb이면 안전 문자열만 리턴.
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../utils/logger.dart';
import '../services/hive_service.dart';
import '../bridge/signal_bus.dart';

/// KWhale 앱 생명주기 매니저
class AppLifecycleManager extends WidgetsBindingObserver {
  AppLifecycleManager(this.ref) {
    _appStartTime = DateTime.now();
    _lastResumeTime = _appStartTime;

    // 위젯 트리 안에서만 생성된다는 전제라 WidgetsBinding.instance는 존재해야 정상.
    assert(
      WidgetsBinding.instance != null,
      'AppLifecycleManager constructed before WidgetsFlutterBinding.ensureInitialized()',
    );
    WidgetsBinding.instance.addObserver(this);

    log.i('[Lifecycle] Initialized');
  }

  // Riverpod ref (SignalBus 등 DI를 얻기 위해 보관)
  final Ref ref;

  // HiveService 싱글톤
  final HiveService _hive = HiveService();

  // ─────────────────────────────────────────────────────────
  // Constants / Tunables
  // ─────────────────────────────────────────────────────────

  /// resume 플리커 방지 (일부 환경에서 resumed 여러 번 튀는 걸 묶어줌)
  static const Duration _resumeDebounce = Duration(milliseconds: 300);

  /// "이 정도 이상 백그라운드면 stale로 간주하고 강한 새로고침 힌트 보내라"
  static const Duration _backgroundThreshold = Duration(minutes: 5);

  /// TTL 캐시 자동 정리 주기
  static const Duration _ttlCleanupInterval = Duration(minutes: 10);

  /// 한 틱에서 정리할 수 있는 최대 만료 엔트리 수
  static const int _ttlCleanupMaxPerTick = 600;

  // ─────────────────────────────────────────────────────────
  // Internal State
  // ─────────────────────────────────────────────────────────

  AppLifecycleState _currentState = AppLifecycleState.resumed;

  DateTime? _appStartTime;
  DateTime? _lastResumeTime;
  DateTime? _lastPauseTime;

  bool _disposed = false;
  bool _hiveInitialized = false;

  // 단순 진단용 카운터
  int _resumeCount = 0;
  int _pauseCount = 0;

  // initialize() 멱등 가드
  Future<void>? _initFuture;

  // 타이머 핸들
  Timer? _resumeDebounceTimer;
  Timer? _ttlCleanupTimer;

  // ─────────────────────────────────────────────────────────
  // Public getters (디버그 / 상태 패널용)
  // ─────────────────────────────────────────────────────────

  AppLifecycleState get currentState => _currentState;
  int get resumeCount => _resumeCount;
  int get pauseCount => _pauseCount;
  bool get isHiveInitialized => _hiveInitialized;
  bool get isDisposed => _disposed;

  Duration get uptime {
    if (_appStartTime == null) return Duration.zero;
    return DateTime.now().difference(_appStartTime!);
  }

  // ─────────────────────────────────────────────────────────
  // Initialization
  // ─────────────────────────────────────────────────────────

  /// 외부에서 한 번만(부트스트랩 시점) 호출해주면 된다.
  ///
  /// 수행 내용:
  /// - Hive init/open 보장 (_ensureHive)
  /// - TTL cleanup loop 시작
  /// - 첫 프레임 직후 foreground 브로드캐스트/스마트 리프레시 힌트
  ///
  /// 멱등:
  /// - 이미 초기화 중이면 동일 Future 재사용
  /// - 이미 dispose된 상태면 그냥 no-op Future 반환 (crash 방지)
  Future<void> initialize() {
    if (_disposed) {
      log.w('[Lifecycle] initialize() called after dispose → ignore');
      return Future.value();
    }
    if (_initFuture != null) {
      log.d('[Lifecycle] initialize() already in progress');
      return _initFuture!;
    }

    _initFuture = _doInitialize();
    return _initFuture!;
  }

  Future<void> _doInitialize() async {
    try {
      log.i('[Lifecycle] Initializing...');

      // 1) Hive 준비 (멱등)
      await _ensureHive();

      // 2) TTL cleanup 루프 시작
      _startTtlCleanupLoop();

      // 3) 첫 프레임 이후 현재 상태가 resumed면 즉시 브로드캐스트
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (_disposed) return;
        if (_currentState == AppLifecycleState.resumed) {
          _onSmartResumeCheck();
          _emitForegroundSignal();
        }
      });

      log.i('[Lifecycle] ✅ Ready');
    } catch (e, st) {
      log.e('[Lifecycle] ❌ Initialization failed', e, st);
      rethrow;
    } finally {
      _initFuture = null;
    }
  }

  /// HiveService 초기화 보장.
  ///
  /// - 이미 초기화돼 있으면 바로 return
  /// - dispose 이후면 skip
  /// - main()에서 미리 hive.init() / openKWhaleBoxes()를 끝냈어도
  ///   여기서 다시 호출해도 HiveService 쪽이 멱등이라 안전
  ///   (즉 main() 없이 ProviderScope만으로 돌리는 Storybook/Test도 살 수 있음)
  Future<void> _ensureHive() async {
    if (_disposed) {
      log.w('[Lifecycle] _ensureHive() after dispose → skip');
      return;
    }
    if (_hiveInitialized) {
      log.d('[Lifecycle] Hive already initialized');
      return;
    }

    try {
      await _hive.init();
      await _hive.openKWhaleBoxes();

      _hiveInitialized = true;
      _hive.logStatus();
      log.i('[Lifecycle] Hive initialized');
    } catch (e, st) {
      log.e('[Lifecycle] Hive init failed', e, st);
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────
  // TTL Cache Cleanup Loop
  // ─────────────────────────────────────────────────────────

  /// TTL 만료된 캐시를 주기적으로 지워 메모리/디스크 누적을 막는다.
  ///
  /// - _disposed == true 면 즉시 리턴
  /// - Hive가 아직 초기화 전이면 리턴
  /// - 재시작 시 기존 타이머를 cancel해서 이중 루프 방지
  void _startTtlCleanupLoop() {
    _ttlCleanupTimer?.cancel();

    _ttlCleanupTimer = Timer.periodic(_ttlCleanupInterval, (_) async {
      if (_disposed || !_hiveInitialized) return;

      try {
        final removed =
            await _hive.cleanupExpiredCache(max: _ttlCleanupMaxPerTick);
        if (removed > 0) {
          log.d('[Lifecycle] TTL cleanup removed=$removed');
        }
      } catch (e, st) {
        log.w('[Lifecycle] TTL cleanup error', e, st);
      }
    });

    log.d(
      '[Lifecycle] TTL cleanup loop started '
      '(${_ttlCleanupInterval.inMinutes}m interval)',
    );
  }

  // ─────────────────────────────────────────────────────────
  // Lifecycle callbacks (Flutter)
  // ─────────────────────────────────────────────────────────

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;

    final prev = _currentState;
    _currentState = state;
    log.d('[Lifecycle] ${prev.name} → ${state.name}');

    switch (state) {
      case AppLifecycleState.resumed:
        _resumeCount++;
        _lastResumeTime = DateTime.now();
        _debouncedResume();
        break;

      case AppLifecycleState.paused:
        _pauseCount++;
        _lastPauseTime = DateTime.now();
        _onPaused();
        break;

      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        // iOS에서 inactive/paused 순서가 바뀌거나
        // web에서 hidden 상태 등은 크게 의미 없으니 지금은 패스
        break;

      case AppLifecycleState.detached:
        // 앱 종료 직전. 여기서 안전 정리.
        dispose();
        break;
    }
  }

  /// resume 디바운스:
  /// 일부 플랫폼(특히 안드로이드)에서 resumed 이벤트가 짧은 간격으로
  /// 여러 번 튀는 걸 한 번으로 압축한다.
  void _debouncedResume() {
    _resumeDebounceTimer?.cancel();
    _resumeDebounceTimer = Timer(_resumeDebounce, () {
      if (!_disposed) _onResumed();
    });
  }

  void _onResumed() {
    if (_disposed) return;

    log.i('[Lifecycle] 📱 Resumed');

    // 오래 백그라운드였으면 강한 새로고침 힌트, 아니면 캐시기반 리로드 힌트
    _onSmartResumeCheck();

    // 전역 bus에 foreground 시그널 브로드캐스트
    _emitForegroundSignal();
  }

  void _onPaused() {
    if (_disposed) return;

    log.i('[Lifecycle] 🌙 Paused');

    // 전역 bus에 background 시그널 브로드캐스트
    _emitBackgroundSignal();
  }

  // ─────────────────────────────────────────────────────────
  // Smart resume logic
  // ─────────────────────────────────────────────────────────
  //
  // pause 이후 얼마나 오래 있었는지 계산해서:
  // - 오래면 "kw.refresh" (데이터 다시 긁어)
  // - 짧으면 "kw.reloadFromCache" (화면만 빠르게 리드로우)
  //
  // UI 쪽은 이 시그널을 listen해서 적절히 반응하면 된다.
  void _onSmartResumeCheck() {
    final bgDuration = _backgroundDurationSinceLastPause();

    if (bgDuration > Duration.zero) {
      log.d('[Lifecycle] backgroundDuration=${_fmt(bgDuration)}');
    }

    if (bgDuration >= _backgroundThreshold) {
      _emitRefreshHint(reason: 'bg>=${_backgroundThreshold.inMinutes}m');
    } else {
      _emitReloadFromCacheHint(
        reason: 'bg<${_backgroundThreshold.inMinutes}m',
      );
    }
  }

  Duration _backgroundDurationSinceLastPause() {
    if (_lastPauseTime == null) return Duration.zero;
    return DateTime.now().difference(_lastPauseTime!);
    // NOTE: inactive/hidden 등은 아직 합산 안 함.
    // 필요하면 여기서도 기록해서 합칠 수 있다.
  }

  // ─────────────────────────────────────────────────────────
  // SignalBus bridge
  // ─────────────────────────────────────────────────────────
  //
  // SignalBus는 앱 전역 이벤트 버스.
  // emitForegrounded() 등은
  //  - legacy typed(AppForegrounded()) 신호
  //  - AppEvent('app.foregrounded') 브로드캐스트
  // 둘 다 쏜다.
  //
  // _safeBusCall() 로 감싸서
  // 테스트/스토리북처럼 bus가 안 깔린 환경에서도 터지지 않게 한다.

  void _emitForegroundSignal() {
    _safeBusCall((bus) {
      bus.emitForegrounded();
      log.i('[Lifecycle] 🔔 signal: app.foregrounded');
    });
  }

  void _emitBackgroundSignal() {
    _safeBusCall((bus) {
      bus.emitBackgrounded();
      log.i('[Lifecycle] 🔔 signal: app.backgrounded');
    });
  }

  void _emitRefreshHint({required String reason}) {
    _safeBusCall((bus) {
      bus.emitType('kw.refresh', {'reason': reason}, /*sticky=*/ false);
      log.i('[Lifecycle] 🔁 kw.refresh (reason=$reason)');
    });
  }

  void _emitReloadFromCacheHint({required String reason}) {
    _safeBusCall((bus) {
      bus.emitType('kw.reloadFromCache', {'reason': reason}, false);
      log.i('[Lifecycle] ♻️ kw.reloadFromCache (reason=$reason)');
    });
  }

  /// SignalBus 미주입/미override 환경(예: 위젯 테스트)에서 안전하게 호출하기 위한 래퍼.
  void _safeBusCall(void Function(SignalBus) fn) {
    try {
      final bus = ref.read(signalBusProvider);
      fn(bus);
    } catch (_) {
      // bus가 아직 ProviderScope에 안 깔린 경우는 그냥 무시
    }
  }

  // ─────────────────────────────────────────────────────────
  // Public cache ops (optional debug hooks)
  // ─────────────────────────────────────────────────────────

  /// 캐시/설정류만 삭제하고 watchlist 등은 유지
  Future<void> clearAllCache() async {
    if (_disposed || !_hiveInitialized) return;
    await _hive.clearAllData();
    log.i('[Lifecycle] 🧹 Cleared general cache (watchlist kept)');
  }

  /// Hive 전체 날리기 (개발/디버그용)
  Future<void> nukeEverything() async {
    if (_disposed || !_hiveInitialized) return;
    await _hive.clearEverything();
    log.w('[Lifecycle] 💣 Nuke everything (watchlist included)');
  }

  // ─────────────────────────────────────────────────────────
  // Diagnostics / Status
  // ─────────────────────────────────────────────────────────

  /// 현재 상태를 Map으로 리턴 (디버그 UI에서 그대로 보여주기 좋음)
  Map<String, dynamic> getStatus() {
    return {
      'lifecycle': {
        'state': _currentState.name,
        'uptime': _fmt(uptime),
        'resume_count': _resumeCount,
        'pause_count': _pauseCount,
        'last_resume': _lastResumeTime?.toIso8601String(),
        'last_pause': _lastPauseTime?.toIso8601String(),
      },
      'timers': {
        'ttl_cleanup_interval_min': _ttlCleanupInterval.inMinutes,
        'ttl_cleanup_max_per_tick': _ttlCleanupMaxPerTick,
      },
      'bg_policy': {
        'bg_threshold_min': _backgroundThreshold.inMinutes,
      },
      'hive': {
        'initialized': _hiveInitialized,
      },
      'platform': {
        'os': _platformOS(),
        'ver': _platformVer(),
      },
      'timestamp': DateTime.now().toIso8601String(),
    };
  }

  /// HiveService.getDataSummary()까지 합친 진단용 풀 스냅샷
  Map<String, dynamic> getAllStats() {
    Map<String, dynamic> hiveSummary = {'error': 'hive_not_ready'};
    try {
      hiveSummary = _hive.getDataSummary();
    } catch (_) {
      // hive 미초기화거나 오류면 기본값 유지
    }

    return {
      'app': getStatus(),
      'hive': hiveSummary,
    };
  }

  /// 상태를 로그에 덤프 (개발자용)
  void logStatus() {
    log.d('[Lifecycle] ===== Status =====');
    log.d(getStatus().toString());
    if (_hiveInitialized) {
      _hive.logStatus();
    }
  }

  // ─────────────────────────────────────────────────────────
  // Dispose
  // ─────────────────────────────────────────────────────────

  /// Lifecycle 매니저 정리 루틴.
  ///
  /// - 타이머 취소
  /// - WidgetsBinding observer 해제
  /// - HiveService.dispose() 호출
  ///   (HiveService 쪽에서 kDebugMode일 때만 실제 Hive.close() 하고,
  ///    릴리스 빌드는 그냥 keep-alive)
  /// - _disposed=true
  ///
  /// 중복 호출해도 안전하다.
  void dispose() {
    if (_disposed) return;

    log.i('[Lifecycle] Disposing...');

    try {
      _resumeDebounceTimer?.cancel();
      _resumeDebounceTimer = null;

      _ttlCleanupTimer?.cancel();
      _ttlCleanupTimer = null;

      if (WidgetsBinding.instance != null) {
        WidgetsBinding.instance.removeObserver(this);
      }

      if (_hiveInitialized) {
        _hive.dispose();
      }
    } catch (e, st) {
      log.e('[Lifecycle] Dispose error', e, st);
    } finally {
      _disposed = true;
      log.i('[Lifecycle] ✅ Disposed');
    }
  }

  // ─────────────────────────────────────────────────────────
  // Helpers
  // ─────────────────────────────────────────────────────────

  /// 사람이 보기 편한 Duration 문자열.
  String _fmt(Duration d) {
    final days = d.inDays;
    final hrs = d.inHours % 24;
    final mins = d.inMinutes % 60;
    final secs = d.inSeconds % 60;

    if (days > 0) return '${days}d ${hrs}h ${mins}m';
    if (hrs > 0) return '${hrs}h ${mins}m ${secs}s';
    if (mins > 0) return '${mins}m ${secs}s';
    return '${secs}s';
  }

  /// kIsWeb 여부를 감안해서 안전하게 OS 문자열 뽑는 헬퍼
  String _platformOS() {
    if (kIsWeb) return 'web';
    try {
      return Platform.operatingSystem;
    } catch (_) {
      return 'unknown';
    }
  }

  String _platformVer() {
    if (kIsWeb) return 'n/a';
    try {
      return Platform.operatingSystemVersion;
    } catch (_) {
      return 'n/a';
    }
  }
}

// ─────────────────────────────────────────────────────────
// Riverpod Provider
// ─────────────────────────────────────────────────────────
//
// ref.read(appLifecycleManagerProvider).initialize() 로 외부에서 호출.
// ref.onDispose(...)로 ProviderScope 내려갈 때 자동 정리.
//
// 일반적인 앱에서는 ProviderScope 루트에서 한 번만 살아있다고 가정.
final appLifecycleManagerProvider = Provider<AppLifecycleManager>((ref) {
  final mgr = AppLifecycleManager(ref);
  ref.onDispose(mgr.dispose);
  return mgr;
});
