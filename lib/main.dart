import 'dart:ui' as ui show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/services/hive_service.dart';
import 'core/config/app_config.dart';
import 'core/di/kw_providers.dart';
import 'app.dart'; // KWhaleApp (MaterialApp + routes) 정의 파일

/// 앱 엔트리포인트
///
/// 부트 순서:
/// 1. Flutter 바인딩 보장
/// 2. HiveService 싱글톤 준비 (init + K-Whale 박스 오픈)
/// 3. AppConfig(dart-define 기반) 로드
/// 4. ProviderScope에서 hive/config를 overrideWithValue로 주입
/// 5. runApp(KWhaleApp)
///
/// 중요한 계약:
/// - HiveService / AppConfig 는 전역 싱글톤처럼 override 주입된다.
///   -> 이후 모든 provider(ref.watch(...))는 같은 인스턴스를 본다.
/// - HiveService.init() / openKWhaleBoxes() 는 멱등이라
///   다른 계층(KWLocalDS.init(), AppLifecycleManager.initialize())에서
///   한 번 더 호출돼도 안전하다.
///
/// 웹/스토리북/위젯테스트 등에서 main()을 통하지 않고 ProviderScope만
/// 따로 만들 경우도 고려해서,
/// kwLocalDsProvider / kwCacheProvider 쪽에서는 hive.init()을
/// 다시 한 번 호출하도록 구현돼 있다(역시 멱등).
Future<void> main() async {
  // ─────────────────────────────────────────────
  // 0) Flutter 엔진 / 채널 초기화
  // ─────────────────────────────────────────────
  WidgetsFlutterBinding.ensureInitialized();

  // 전역 에러 훅 (선택 사항이지만 넣어두면 디버깅 편함)
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    // 여기에 crashlytics 등 연동 가능
  };
  ui.PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    // 여기도 crashlytics 등 연결 가능
    // true를 리턴하면 프레임워크가 에러를 다시 던지지 않는다.
    return false;
  };

  // ─────────────────────────────────────────────
  // 1) HiveService 싱글톤 준비
  // ─────────────────────────────────────────────
  //
  // HiveService는 우리가 만든 전역 싱글톤 래퍼.
  // - init()            : Hive.initFlutter() + 공용 box(openBox)
  // - openKWhaleBoxes() : kwhale 전용 box들(persons/assets/...) open
  //
  // 이 두 단계가 끝나면:
  // - watchlistBox / settingsBox / cacheBox 등 바로 접근 가능
  // - K-Whale 로컬 데이터 박스도 이미 열린 상태라
  //   첫 화면에서 박스 오픈 I/O 기다리는 딜레이를 줄일 수 있다.
  final hive = HiveService();
  try {
    await hive.init();
    await hive.openKWhaleBoxes();
  } catch (e, st) {
    // 여기서 잡히면 앱 부팅 자체가 불가능한 상태일 가능성이 높다.
    // 정책적으로는 fail-fast가 맞으므로 rethrow.
    // (필요하면 여기서 특정 에러 화면 runApp으로 띄우는 것도 가능)
    // ignore: avoid_print
    print('[main] Hive init failed: $e\n$st');
    rethrow;
  }

  // ─────────────────────────────────────────────
  // 2) AppConfig 로드
  // ─────────────────────────────────────────────
  //
  // AppConfig.initFromEnvironment():
  //   --dart-define 으로 주입된 값(KWH_ENV, API_BASE 등)을 읽고
  //   TTL/feature flags/logLevel까지 포함한 런타임 설정을 만든다.
  //
  // prod 환경에서 API_BASE가 없으면 StateError로 던져서 fail-fast한다.
  final config = await AppConfig.initFromEnvironment();

  // 필요하면 여기서 전역 로깅 레벨 커스터마이징 가능:
  //   setLogLevel(parseLogLevel(config.logLevel));

  // ─────────────────────────────────────────────
  // 3) runApp with ProviderScope overrides
  // ─────────────────────────────────────────────
  //
  // ProviderScope에 overrides를 건다:
  // - kwHiveServiceProvider → 우리가 방금 init/open까지 끝낸 hive
  // - appConfigProvider     → 우리가 방금 로드한 config
  //
  // 이렇게 하면:
  // * ref.watch(kwHiveServiceProvider) 어디서든 '동일 hive 인스턴스'
  // * ref.watch(appConfigProvider)     어디서든 '동일 config 인스턴스'
  //
  // 이후 부트스트랩 화면(KWBootstrapPage)은
  // - AppLifecycleManager.initialize() 호출 (TTL cleanup loop 등)
  // - kwBootstrapProvider.future (시드 ingest & 인덱스 빌드)
  // - 완료 후 /home 으로 pushReplacement
  runApp(
    ProviderScope(
      overrides: [
        kwHiveServiceProvider.overrideWithValue(hive),
        appConfigProvider.overrideWithValue(config),
        // (선택) signalBusProvider도 여기서 overrideWithValue(...)로
        // 싱글톤 고정할 수 있음. 지금은 기본 Provider 인스턴스 사용.
      ],
      child: const KWhaleApp(),
    ),
  );
}
