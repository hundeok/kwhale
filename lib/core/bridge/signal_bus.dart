// lib/core/bridge/signal_bus.dart
//
// KWhale SignalBus
//
// 목적:
// 1) 전역 브로드캐스트 이벤트 버스 (AppEvent 기반)
//    - payload-only, 채널명은 payload['type']에 넣는 규칙
//    - 예) emitType('kwhale.ingest.done', {'assets': 999}, sticky: true);
//
// 2) 레거시 typed signal (AppSignal 상속 클래스)도 지원
//    - fire(AppForegrounded()) / on<AppForegrounded>()
//    - 필요 없으면 안 써도 됨
//
// 유틸:
// - onEventType('app.foregrounded') 같이 특정 타입만 listen
// - onceEventType('kwhale.ingest.done') 등 1회성 Future
// - sticky lastEvent(type) 으로 마지막 이벤트 바로 조회
//
// Riverpod 사용:
//   final bus = ref.watch(signalBusProvider);
//   bus.emitType('app.foregrounded');
//   ref.listen(signalBusProvider, ... ) 이런 식으로도 가능
//
// 안정화 변경점:
// - emitType()에서 null/빈 type 들어오면 assert로 막고 방어 처리
//   (빈 문자열이면 lastEventByType 키가 ""로 들어가거나
//    애매한 브로드캐스트가 생길 수 있음 → 조기 감지)
// - dispose() 이후 호출되는 emit/fire에서 throw 안 하고 조용히 무시하되,
//   _closed 플래그는 읽기 전용 getter로 노출해서 디버깅 시 상태 확인 가능.
// - onceEventType/once<T>() Future가 타임아웃 시 던지는 건 기존 동작 유지.
//   (UI 쪽에서 try/catch로 안전 처리 예상)
//
// 나머지 API 표면은 기존 유지.

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_event.dart';

/// 선택 사용용: "타입드" 신호 베이스
/// 화면/도메인 코드에서 강하게 타입 구분하고 싶을 때 쓴다.
abstract class AppSignal {}

/// 앱이 포그라운드로 복귀했다고 알림
class AppForegrounded extends AppSignal {}

/// 앱이 백그라운드로 내려갔다고 알림
class AppBackgrounded extends AppSignal {}

/// 네트워크가 다시 붙었다고 알림 (ex. offline → online)
class NetworkReconnected extends AppSignal {}

class SignalBus {
  SignalBus();

  // AppEvent 방송용 컨트롤러 (broadcast로 다수 listener 허용)
  final StreamController<AppEvent> _eventCtrl =
      StreamController<AppEvent>.broadcast();

  // 레거시 typed-signal 방송용 컨트롤러
  final StreamController<AppSignal> _signalCtrl =
      StreamController<AppSignal>.broadcast();

  // sticky 이벤트 저장소 (type -> 마지막 AppEvent)
  final Map<String, AppEvent> _lastEventByType = <String, AppEvent>{};

  bool _closed = false;
  bool get isClosed => _closed;

  // ────────────────────────────────────────────────────────
  // AppEvent 경로 (권장 방식)
  // ────────────────────────────────────────────────────────

  /// AppEvent를 직접 전송.
  /// sticky=true면 payload['type'] 기준으로 마지막 이벤트 기록.
  void emit(AppEvent e, {bool sticky = false}) {
    if (_closed) return;
    try {
      final t = e.type;
      if (sticky && t != null && t.isNotEmpty) {
        _lastEventByType[t] = e;
      }
      _eventCtrl.add(e);
    } catch (_) {
      // 스트림이 이미 닫혔거나 리스너 에러 등은 삼킨다.
    }
  }

  /// 간편 전송:
  ///   emitType('kwhale.ingest.done', {'assets': 123}, true);
  ///
  /// 내부적으로 payload['type']=type 을 강제 세팅해준다.
  /// type이 null/빈 문자열이면 assert로 잡고 그냥 return (fail fast).
  void emitType(
    String type, [
    Map<String, dynamic>? data,
    bool sticky = false,
  ]) {
    // 개발 단계에서만 죽이고, 릴리즈에서는 no-op으로 빠지게
    assert(
      type.trim().isNotEmpty,
      'SignalBus.emitType called with empty `type`',
    );
    if (_closed) return;
    if (type.trim().isEmpty) {
      // 릴리즈 환경 방어: 빈 타입이면 이벤트 버리지 않고 그냥 조용히 skip.
      return;
    }

    final payload = <String, dynamic>{
      'type': type,
      ...(data ?? const {}),
    };
    emit(AppEvent.now(payload), sticky: sticky);
  }

  /// 모든 AppEvent broadcast 구독
  Stream<AppEvent> onAllEvents() => _eventCtrl.stream;

  /// 특정 타입(=payload['type'])만 필터해서 구독
  Stream<AppEvent> onEventType(String type) {
    return _eventCtrl.stream.where((e) => e.type == type);
  }

  /// 특정 타입 이벤트 "한 번만" 기다림 (리턴: Future)
  /// timeout을 주면 기한 내에 이벤트가 안 오면 Future가 timeout 예외를 throw.
  Future<AppEvent> onceEventType(String type, {Duration? timeout}) {
    final Future<AppEvent> base = onEventType(type).first;
    return (timeout == null) ? base : base.timeout(timeout);
  }

  /// sticky lastEvent 조회
  /// - 최근 sticky=true로 보낸 emitType(type, ..., sticky: true)의 마지막 값
  AppEvent? lastEvent(String type) => _lastEventByType[type];

  // ────────────────────────────────────────────────────────
  // Typed AppSignal 경로 (선택 사용: 꼭 필요 없으면 무시해도 됨)
  // ────────────────────────────────────────────────────────

  /// 타입드 신호 발송
  void fire(AppSignal signal) {
    if (_closed) return;
    try {
      _signalCtrl.add(signal);
    } catch (_) {
      // swallow
    }
  }

  /// 특정 타입의 신호 스트림 구독
  ///   bus.on<AppForegrounded>().listen(...)
  Stream<T> on<T extends AppSignal>() {
    return _signalCtrl.stream.where((e) => e is T).cast<T>();
  }

  /// 특정 타입 신호 딱 한 번만 기다림
  /// timeout 있으면 위와 동일하게 Future.timeout 사용
  Future<T> once<T extends AppSignal>({Duration? timeout}) {
    final Future<T> base = on<T>().first;
    return (timeout == null) ? base : base.timeout(timeout);
  }

  // ────────────────────────────────────────────────────────
  // 자주 쓰는 시스템 신호 묶음
  // AppEvent + AppSignal 둘 다 쏴준다 (둘 중 편한 쪽 사용)
  // ────────────────────────────────────────────────────────

  void emitForegrounded() {
    fire(AppForegrounded());
    emitType('app.foregrounded');
  }

  void emitBackgrounded() {
    fire(AppBackgrounded());
    emitType('app.backgrounded');
  }

  void emitNetworkReconnected() {
    fire(NetworkReconnected());
    emitType('net.reconnected');
  }

  // ────────────────────────────────────────────────────────
  // 정리
  // ────────────────────────────────────────────────────────

  void dispose() {
    if (_closed) return;
    _closed = true;

    // StreamController.close()는 Future를 반환한다.
    // 여기서는 굳이 기다릴 필요 없고, unawaited 로 처리.
    unawaited(_eventCtrl.close());
    unawaited(_signalCtrl.close());

    _lastEventByType.clear();
  }
}

/// Riverpod Provider
///
/// ref.watch(signalBusProvider) 로 어디서든 접근 가능.
/// ref.onDispose(...) 로 위젯 스코프 종료 시 정리도 같이 해줌.
///
/// 일반적으로는 앱 전체에서 하나만 쓰니까
/// ProviderScope 루트에서 overrideWithValue로 싱글톤을 넘겨도 된다.
/// (ex.
///   final bus = SignalBus();
///   runApp(
///     ProviderScope(
///       overrides: [
///         signalBusProvider.overrideWithValue(bus),
///       ],
///       child: AppRoot(),
///     ),
///   );
/// )
final signalBusProvider = Provider<SignalBus>((ref) {
  final bus = SignalBus();
  ref.onDispose(bus.dispose);
  return bus;
});
