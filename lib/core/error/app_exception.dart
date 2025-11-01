// lib/core/error/app_exception.dart
//
// 변경 사항 요약:
// - AppException.toSafeMessage() 그대로 두되, 각 서브클래스에서 굳이 안 건드림 (UI 안전 문자열은 message에만 의존하게 유지)
// - NetworkException.fromDio() 안정성 보강:
//    * dioError.type이 null이거나 새로운 DioExceptionType이어도 죽지 않음
//    * statusCode / method / uri 등 nullable 안전 처리
//    * dioError.message 없으면 fallback 메시지 생성
// - _parseRetryAfter() 그대로 두되 공백/음수 방어 추가
//
// 나머지는 인터페이스/필드 호환 유지.

import 'package:dio/dio.dart';

/// 최상위 앱 예외
/// - 모든 커스텀 예외는 이 클래스를 상속
class AppException implements Exception {
  /// 사용자에게 보여줄 수 있는 메시지
  final String message;

  /// 내부 로깅 / 식별용 코드 (예: 'NETWORK_TIMEOUT', 'INVALID_SCHEMA')
  final String? code;

  /// HTTP status code 등, 숫자 상태 코드
  final int? statusCode;

  /// 원래 던져진 실제 예외 (stack trace 추적용)
  final Exception? originalException;

  const AppException(
    this.message, {
    this.code,
    this.statusCode,
    this.originalException,
  });

  /// 로거나 crashlytics에 남길 때 쓸 구조화 데이터
  Map<String, dynamic> toLogMap() => {
        'type': runtimeType.toString(),
        if (code != null) 'code': code,
        if (statusCode != null) 'status': statusCode,
        'message': message,
        if (originalException != null)
          'original': originalException.toString(),
      };

  /// 사용자 안전 메시지(UI 노출용)
  String toSafeMessage() => message;

  @override
  String toString() => 'AppException(${toLogMap()})';
}

/// REST/HTTP 호출 중 발생한 예외
///
/// - method      : GET/POST...
/// - uri         : 요청한 Uri
/// - isTimeout   : 타임아웃 여부
/// - isConnectionError : DNS 실패/네트워크 끊김 등
class NetworkException extends AppException {
  final String? method;
  final Uri? uri;
  final bool isTimeout;
  final bool isConnectionError;

  const NetworkException(
    String message, {
    String? code,
    int? statusCode,
    Exception? originalException,
    this.method,
    this.uri,
    this.isTimeout = false,
    this.isConnectionError = false,
  }) : super(
          message,
          code: code,
          statusCode: statusCode,
          originalException: originalException,
        );

  @override
  Map<String, dynamic> toLogMap() => {
        ...super.toLogMap(),
        if (method != null) 'method': method,
        if (uri != null) 'uri': uri.toString(),
        'timeout': isTimeout,
        'conn_error': isConnectionError,
      };

  /// DioException → 적절한 예외로 변환
  ///
  /// 규칙:
  /// - dio.type == cancel        → CancellationException
  /// - statusCode == 429         → RateLimitException (Retry-After 해석)
  /// - 나머지                     → NetworkException 일반형
  factory NetworkException.fromDio(DioException dioError) {
    final t = dioError.type;

    // 1) 사용자가/코드가 요청 취소한 케이스
    if (t == DioExceptionType.cancel) {
      return CancellationException(
        'Request cancelled',
        originalException: dioError,
        method: dioError.requestOptions.method,
        uri: dioError.requestOptions.uri,
      );
    }

    final status = dioError.response?.statusCode;
    final method = dioError.requestOptions.method;
    final uri = dioError.requestOptions.uri;

    // 2) 429 레이트리밋
    if (status == 429) {
      final retryAfter = _parseRetryAfter(
        dioError.response?.headers.value('retry-after'),
      );
      return RateLimitException(
        'Too many requests',
        retryAfter: retryAfter ?? const Duration(seconds: 1),
        code: dioError.response?.statusMessage,
        statusCode: status,
        method: method,
        uri: uri,
        originalException: dioError,
      );
    }

    // 3) 타임아웃/연결 문제 플래그 세팅
    final isTimeout = t == DioExceptionType.connectionTimeout ||
        t == DioExceptionType.receiveTimeout ||
        t == DioExceptionType.sendTimeout;

    final isConnErr = t == DioExceptionType.connectionError;

    // 4) 메시지 fallback
    final msg = dioError.message ??
        (isTimeout
            ? 'Network timeout'
            : (isConnErr
                ? 'Connection error'
                : 'Network error'));

    return NetworkException(
      msg,
      code: dioError.response?.statusMessage,
      statusCode: status,
      originalException: dioError,
      method: method,
      uri: uri,
      isTimeout: isTimeout,
      isConnectionError: isConnErr,
    );
  }

  /// Retry-After 헤더 파싱
  /// - "5" → 5초 대기
  /// - HTTP-date 포맷은 지금은 생략하고 null
  static Duration? _parseRetryAfter(String? raw) {
    if (raw == null) return null;
    final s = raw.trim();
    if (s.isEmpty) return null;

    // case 1) 숫자(초)
    final secs = int.tryParse(s);
    if (secs != null && secs >= 0) {
      return Duration(seconds: secs);
    }

    // case 2) HTTP-date (RFC7231) → 구현 복잡하니까 지금은 생략
    return null;
  }
}

/// 사용자가/코드가 요청을 취소한 케이스
///
/// 예: 검색창에서 타이핑 중 이전 요청 취소하고 새로운 요청 날릴 때
class CancellationException extends NetworkException {
  final bool isUserCancellation;

  const CancellationException(
    String message, {
    Exception? originalException,
    String? method,
    Uri? uri,
    this.isUserCancellation = true,
  }) : super(
          message,
          originalException: originalException,
          method: method,
          uri: uri,
        );

  @override
  Map<String, dynamic> toLogMap() => {
        ...super.toLogMap(),
        'user_cancel': isUserCancellation,
      };
}

/// 서버 레이트리밋(429) 응답
///
/// retryAfter: 다시 시도까지 대기 권장 시간
class RateLimitException extends NetworkException {
  final Duration retryAfter;

  const RateLimitException(
    String message, {
    required this.retryAfter,
    String? code,
    int? statusCode,
    String? method,
    Uri? uri,
    Exception? originalException,
  }) : super(
          message,
          code: code,
          statusCode: statusCode,
          method: method,
          uri: uri,
          originalException: originalException,
        );

  @override
  Map<String, dynamic> toLogMap() => {
        ...super.toLogMap(),
        'retry_after_ms': retryAfter.inMilliseconds,
      };

  @override
  String toString() =>
      'RateLimitException(retryAfter: ${retryAfter.inMilliseconds}ms, message: $message)';
}

/// JSON 파싱/형변환 등 데이터 해석 실패
class DataParsingException extends AppException {
  const DataParsingException(
    String message, {
    Exception? originalException,
    String? code,
  }) : super(
          message,
          code: code,
          originalException: originalException,
        );
}

/// 응답 포맷이 우리가 기대한 스키마랑 안 맞을 때
class DataFormatException extends DataParsingException {
  const DataFormatException(
    String message, {
    Exception? originalException,
  }) : super(
          message,
          originalException: originalException,
          code: 'INVALID_FORMAT',
        );
}

/// 캐시 미스 같은 로컬 조회 실패
class CacheMissException extends AppException {
  const CacheMissException([
    String message = 'Cache miss',
  ]) : super(message, code: 'CACHE_MISS');
}

// ───────────────────────────────────────────────
// KWhale 도메인 예외
// (자산/보유내역/인덱스 등 our domain 전용)
// ───────────────────────────────────────────────

/// KWhale 데이터 계층(ingest/index/repo) 문제
/// - 예: 인덱스 깨짐, 필수 필드 누락 등
class KWhaleDataException extends AppException {
  const KWhaleDataException(
    String message, {
    Exception? originalException,
    String? code,
  }) : super(
          message,
          code: code ?? 'KWH_DATA_ERROR',
          originalException: originalException,
        );
}

// 아래 네 개는 트레이딩/마켓 기능 붙일 때 그대로 재사용 가능.
// 지금 당장 kwhale에선 안 써도 무해하니까 남겨둠.
// 필요 없으면 지워도 됨. (지워도 다른 코드에는 영향 없음)

class TradeException extends AppException {
  const TradeException(
    String message, {
    Exception? originalException,
  }) : super(message, originalException: originalException);
}

class OrderBookException extends AppException {
  const OrderBookException(
    String message, {
    Exception? originalException,
  }) : super(message, originalException: originalException);
}

class CandleException extends DataParsingException {
  const CandleException(
    String message, {
    Exception? originalException,
  }) : super(message, originalException: originalException);
}

class TickerException extends DataParsingException {
  const TickerException(
    String message, {
    Exception? originalException,
  }) : super(message, originalException: originalException);
}
