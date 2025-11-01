// lib/core/extensions/result.dart
//
// Result<T, E>
// - 함수/리포지토리/서비스에서 throw 대신 반환할 수 있는 Either 스타일 유틸.
//
// 사용 예:
// Future<Result<User, AppException>> loadUser(...) async {
//   try {
//     final user = await api.fetchUser(...);
//     return Ok(user);
//   } on DioException catch (dioErr) {
//     return Err(NetworkException.fromDio(dioErr));
//   } catch (e) {
//     return Err(AppException('unknown error', originalException: e is Exception ? e : null));
//   }
// }
//
// UI 쪽:
// final r = await loadUser(...);
// r.when(
//   ok: (user) => showUser(user),
//   err: (e)   => showError(e.toSafeMessage()),
// );
//
// 추가로 thenAsync() 같은 체이닝도 지원.
// ex)
// final r2 = await r.thenAsync((user) => repo.loadHoldings(user.id));
//
// ⚠ 변경점 (안전성 개선)
// - thenAsync()의 반환 타입이 Result<U, AppException> 으로 넓어졌다.
//   왜?
//   예전 구현은 Result<U, E>를 리턴하면서 내부에서
//   "잡은 예외 e(AppException)을 E로 캐스팅" 했기 때문에,
//   E와 e의 실제 런타임 타입이 안 맞으면 cast 에러로 크래시 날 수 있었다.
//   이제는 에러 타입을 AppException으로 상향(widen)해서
//   그런 다운캐스트가 절대 안 일어나도록 막았다.
//

import 'package:meta/meta.dart';
import '../error/app_exception.dart';

@immutable
sealed class Result<T, E extends AppException> {
  const Result();

  // ─────────────────────────────────────────────────────────
  // 분기 / 매칭
  // ─────────────────────────────────────────────────────────

  /// 성공/실패에 따라 분기 처리
  R when<R>({
    required R Function(T value) ok,
    required R Function(E error) err,
  }) {
    if (this is Ok<T, E>) {
      return ok((this as Ok<T, E>).value);
    } else {
      return err((this as Err<T, E>).error);
    }
  }

  /// match (네이밍만 다른 alias)
  R match<R>({
    required R Function(T value) onSuccess,
    required R Function(E error) onError,
  }) {
    if (this is Ok<T, E>) {
      return onSuccess((this as Ok<T, E>).value);
    } else {
      return onError((this as Err<T, E>).error);
    }
  }

  // ─────────────────────────────────────────────────────────
  // 상태 helpers
  // ─────────────────────────────────────────────────────────

  bool get isOk => this is Ok<T, E>;
  bool get isErr => this is Err<T, E>;

  /// 성공 값 (없으면 null)
  T? get valueOrNull => isOk ? (this as Ok<T, E>).value : null;

  /// 실패 예외 (없으면 null)
  E? get errorOrNull => isErr ? (this as Err<T, E>).error : null;

  // ─────────────────────────────────────────────────────────
  // map / mapErr
  // ─────────────────────────────────────────────────────────

  /// 성공 값을 변환하고, 에러는 그대로 둔다.
  Result<U, E> map<U>(U Function(T value) f) {
    if (this is Ok<T, E>) {
      return Ok<U, E>(f((this as Ok<T, E>).value));
    } else {
      return Err<U, E>((this as Err<T, E>).error);
    }
  }

  /// 에러를 다른 예외 타입으로 변환한다.
  /// 성공 시에는 기존 값을 유지하되 에러 제네릭만 교체.
  Result<T, F> mapErr<F extends AppException>(F Function(E error) f) {
    if (this is Err<T, E>) {
      final err = (this as Err<T, E>).error;
      return Err<T, F>(f(err));
    }
    return Ok<T, F>((this as Ok<T, E>).value);
  }

  // ─────────────────────────────────────────────────────────
  // thenAsync
  //
  // - 성공일 때만 비동기 후속 작업 실행
  // - 실패면 그냥 실패 전달
  //
  // ⚠ 주의:
  //   반환 타입이 Result<U, AppException> 인 이유는,
  //   후속 비동기 f()에서 어떤 AppException 서브타입이 터질지
  //   컴파일타임에 정확히 보장 못 하기 때문.
  //   (즉, 기존처럼 Result<U, E>로 고집하면 다운캐스트 크래시 가능)
  // ─────────────────────────────────────────────────────────
  Future<Result<U, AppException>> thenAsync<U>(
    Future<U> Function(T value) f,
  ) async {
    // 이미 실패 상태면 에러를 그대로 AppException으로 올려보낸다.
    if (this is Err<T, E>) {
      final err = (this as Err<T, E>).error;
      return Err<U, AppException>(err);
    }

    // 성공 상태면 후속 비동기 실행
    final T value = (this as Ok<T, E>).value;
    try {
      final u = await f(value);
      return Ok<U, AppException>(u);
    } on AppException catch (e) {
      // AppException 계열은 그대로 Err로 래핑
      return Err<U, AppException>(e);
    } catch (err) {
      // 완전 알 수 없는 일반 Exception → UnknownAppException으로 래핑
      return Err<U, AppException>(
        _UnknownAppException(
          'Unhandled error in thenAsync',
          originalException: err is Exception ? err : null,
        ),
      );
    }
  }

  @override
  String toString() {
    if (this is Ok<T, E>) {
      return 'Ok(${(this as Ok<T, E>).value})';
    } else {
      return 'Err(${(this as Err<T, E>).error})';
    }
  }
}

/// 성공 결과
class Ok<T, E extends AppException> extends Result<T, E> {
  final T value;
  const Ok(this.value);
}

/// 실패 결과
class Err<T, E extends AppException> extends Result<T, E> {
  final E error;
  const Err(this.error);
}

/// 내부용 fallback 예외
/// - thenAsync() 등에서 "잡았는데 타입을 확정 못 하는 AppException"
///   케이스를 안전하게 감싸기 위한 용도.
class _UnknownAppException extends AppException {
  const _UnknownAppException(
    String message, {
    Exception? originalException,
  }) : super(
          message,
          code: 'UNKNOWN_APP_EXCEPTION',
          originalException: originalException,
        );

  factory _UnknownAppException.from(AppException e) {
    return _UnknownAppException(
      e.message,
      originalException: e.originalException,
    );
  }
}
