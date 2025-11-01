// lib/core/utils/logger.dart
//
// 전역 로거 + 레벨 파서
//
// 요약:
// - log: 전역 Logger 인스턴스
// - setLogLevel(): 런타임에 로거를 재생성해서 레벨/컬러 옵션 반영
// - parseLogLevel(): AppConfig.logLevel(string) -> Level
//
// 주의:
// logger 패키지 버전에 따라 Logger.printer / Logger.level 같은 필드를
// 직접 읽을 수 없거나 final일 수 있어서,
// '동일하면 그대로 놔두자' 최적화는 빼고 그냥 재생성한다.
//

import 'package:logger/logger.dart';

// 기본 인스턴스 (디폴트는 debug/verbose 쪽으로 시끄럽게)
Logger log = Logger(
  printer: PrettyPrinter(
    methodCount: 0,
    errorMethodCount: 5,
    lineLength: 120,
    colors: true,
    printTime: true,
  ),
  level: Level.debug,
);

/// 런타임 로깅 레벨/옵션 갱신
///
/// 일반적으로 AppConfig.initFromEnvironment() 이후:
///   setLogLevel(parseLogLevel(cfg.logLevel));
///
/// [level]    : Logger 출력 레벨
/// [useColors]: ANSI 컬러 사용 여부 (CI나 테스트 로그 깔끔히 보려면 false)
void setLogLevel(Level level, {bool useColors = true}) {
  log = Logger(
    printer: PrettyPrinter(
      methodCount: 0,
      errorMethodCount: 5,
      lineLength: 120,
      colors: useColors,
      printTime: true,
    ),
    level: level,
  );
}

/// 문자열 → logger.Level 매핑
///
/// 우리가 config/env에서 쓰는 문자열(logLevel)
///   'verbose' | 'debug' | 'info' | 'warning' | 'error' | 'fatal' | 'off' ...
/// 을 logger 패키지의 Level enum으로 바꿔준다.
///
/// 참고로 logger 패키지의 기본 Level enum은:
///   verbose, debug, info, warning, error, wtf, nothing
Level parseLogLevel(String raw) {
  switch (raw.toLowerCase()) {
    case 'trace':
    case 'verbose':
      return Level.verbose;

    case 'debug':
      return Level.debug;

    case 'info':
      return Level.info;

    case 'warn':
    case 'warning':
      return Level.warning;

    case 'error':
      return Level.error;

    case 'wtf':
    case 'fatal':
    case 'critical':
      // 가장 치명적인 레벨 -> logger에서는 wtf로 매핑
      return Level.wtf;

    case 'off':
    case 'silent':
    case 'none':
    case 'nothing':
      // 로깅 끔
      return Level.nothing;

    default:
      // 모르면 그냥 info 정도로
      return Level.info;
  }
}
