// lib/shared/utils/amount_formatter.dart
//
// K-Whale 전용 금액/숫자 포맷 유틸
//
// 쓰임새
// - 큰 돈: "₩12.3억", "₩5,000.0만", "₩4.5조"
// - 작은 금액: "₩12,345"
// - 참여자 수: "6,995명"
// - 퍼센트: "5.6%"
// - null / NaN / 음수 방어
//
// 전제
// - 금액은 기본적으로 원(krw) 정수 단위라고 가정
// - double이 와도 round() 해서 정수화해서 취급
//
// NOTE
// - 기존 코드 호환 위해 formatKrwCompact 등 KRW prefix 메서드도 alias로 제공한다.

import 'package:intl/intl.dart';

class AmountFormatter {
  AmountFormatter._(); // static-only

  // ─────────────────────────────────────────
  // NumberFormat 캐시
  // ─────────────────────────────────────────
  static final NumberFormat _intFmt = NumberFormat('#,###');            // 12,345
  static final NumberFormat _oneDecimalFmt = NumberFormat('#,##0.0');   // 12.3
  static final NumberFormat _twoDecimalFmt = NumberFormat('#,##0.##');  // 12.34 (예비)
  static final NumberFormat _percentFmt = NumberFormat('#,##0.##');     // 5.6

  // ─────────────────────────────────────────
  // PUBLIC API (원화 전용)
  // ─────────────────────────────────────────

  /// 원화 풀 콤마 표기
  ///
  /// 12345678 -> "₩12,345,678"
  /// null     -> "₩-"
  static String formatWonFull(num? amount) {
    final safe = _safeNonNegative(amount);
    if (safe == null) return '₩-';
    return '₩${_intFmt.format(safe)}';
  }

  /// alias for 기존 호출부 호환
  static String formatKrwFull(num? amount) => formatWonFull(amount);

  /// 대시보드/카드 메트릭용 "압축 금액"
  ///
  /// 규칙(원 단위 정수라고 가정):
  /// - 1만 미만: 그냥 "12,345"
  /// - 1만 이상 1억 미만: "94.6만", "3,835.5만"
  /// - 1억 이상 1조 미만: "1.5억", "546.5억"
  /// - 1조 이상 1경 미만: "1.2조"
  /// - 1경 이상: "3.4경"
  ///
  /// 반환은 항상 "₩"까지 붙임.
  ///
  /// 예:
  ///   946000         -> "₩94.6만"
  ///   1572000        -> "₩157.2만"
  ///   150000000      -> "₩1.5억"
  ///   546592000      -> "₩5.5억"
  ///   38355000       -> "₩3,835.5만"
  ///   12105469457000 -> "₩1.2조"
  static String formatWonCompact(num? amount) {
    final safe = _safeNonNegative(amount);
    if (safe == null) return '₩-';

    return '₩${_compactCore(safe)}';
  }

  /// alias for 기존 호출부 호환
  static String formatKrwCompact(num? amount) => formatWonCompact(amount);

  /// 압축 금액에서 '₩'만 뺀 버전.
  /// 카드 안에서 이미 원화 컨텍스트 명확할 때.
  ///
  /// 150000000 -> "1.5억"
  /// null      -> "-"
  static String formatWonShort(num? amount) {
    final safe = _safeNonNegative(amount);
    if (safe == null) return '-';

    return _compactCore(safe);
  }

  /// alias for 기존 호출부 호환
  static String formatKrwShort(num? amount) => formatWonShort(amount);

  /// 참여자 수 "n명"
  ///
  /// 6995 -> "6,995명"
  /// null -> "-명"
  static String formatParticipants(num? n) {
    final safe = _safeNonNegative(n);
    if (safe == null) return '-명';
    return '${_intFmt.format(safe)}명';
  }

  /// 퍼센트 "5.6%"
  ///
  /// null / NaN / Infinity -> "-%"
  /// 소수 둘째자리까지 기본
  static String formatPercent(num? v) {
    if (v == null) return '-%';
    final dv = v.toDouble();
    if (dv.isNaN || dv.isInfinite) return '-%';
    return '${_percentFmt.format(dv)}%';
  }

  // ─────────────────────────────────────────
  // INTERNAL
  // ─────────────────────────────────────────

  /// null / NaN / 음수 / Infinity 방어.
  /// 음수(<0)는 0으로 클램프.
  /// 정수로 반올림해서 반환.
  static int? _safeNonNegative(num? v) {
    if (v == null) return null;
    final d = v.toDouble();
    if (d.isNaN || d.isInfinite) return null;
    if (d < 0) return 0;
    return d.round();
  }

  /// 핵심 한국식 단위 변환:
  ///
  /// 입력: 원 단위 정수 (예: 12105469457000)
  /// 출력: "1.2조", "5.5억", "94.6만", "12,345"
  ///
  /// 단위 기준:
  /// - 만(10^4)
  /// - 억(10^8)
  /// - 조(10^12)
  /// - 경(10^16)
  ///
  /// 표현 규칙:
  /// - 경/조/억: 소수점 첫째 자리까지 ("1.2조", "5.5억")
  /// - 만: 소수점 첫째 자리까지 ("94.6만", "3,835.5만")
  /// - 만 미만: 그냥 콤마 정수 ("12,345")
  static String _compactCore(int amount) {
    const int unitMan = 10000; // 만
    const int unitEok = 100000000; // 억
    const int unitJo = 1000000000000; // 조
    const int unitGyeong = 10000000000000000; // 경

    // 경 단위
    if (amount >= unitGyeong) {
      final v = amount / unitGyeong;
      return '${_oneDecimalFmt.format(v)}경';
    }

    // 조 단위
    if (amount >= unitJo) {
      final v = amount / unitJo;
      return '${_oneDecimalFmt.format(v)}조';
    }

    // 억 단위
    if (amount >= unitEok) {
      final v = amount / unitEok;
      return '${_oneDecimalFmt.format(v)}억';
    }

    // 만 단위
    if (amount >= unitMan) {
      final v = amount / unitMan;
      // 예) amount=38,355,000 -> v=3835.5 -> "3,835.5만"
      return '${_oneDecimalFmt.format(v)}만';
    }

    // 만 미만은 그냥 정수 콤마 ("12,345")
    return _intFmt.format(amount);
  }
}
