// lib/core/utils/date_time.dart
//
// 변경사항:
// 1) DateFormat 매번 new 할 때 locale 미지정 → Intl.defaultLocale 따라가서
//    의도치 않게 숫자 문자셋이 바뀌는 일은 거의 없지만(yyyy/MM/dd 형식은 안전한 편),
//    그래도 포맷터를 static final로 캐싱해서 alloc 줄이고 의도를 명확히 함.
// 2) tryParseDate: DateTime.tryParse는 ISO-8601만 받으니까
//    흔한 "yyyy-MM-dd HH:mm" 같은 로컬 표기도 허용하고 싶으면 추가 파싱 시도.
//    (기존 호출부가 전부 ISO만 던진다면 이 추가 로직은 no-op 성격인데,
//    안전하게 확장해도 역호환은 안 깨짐 -> 기존 포맷이면 그대로 parse 성공.
//    새 포맷이면 이제부터 잘 파싱돼서 null 대신 DateTime 나올 뿐이니까 앱은 더 안정적.)
//    로컬 시간대로 해석 후 toLocal()까지 하지 않고, 그냥 그대로 반환해서
//    호출부가 UTC 가정인지 로컬 가정인지 결정 가능하게 함.
//    실패 시 null 리턴은 동일.
//

import 'package:intl/intl.dart';

class _KwDateFormats {
  // ISO-like full timestamp with minutes (no 'T')
  static final DateFormat ymdHm = DateFormat('yyyy-MM-dd HH:mm');
  // ISO-like date only
  static final DateFormat ymd = DateFormat('yyyy-MM-dd');
  // Fallbacks can be added here later (e.g. 'yyyy/MM/dd HH:mm')
}

extension KWDateX on DateTime {
  /// "2025-01-31" 혹은 구분자 커스텀
  String ymd([String sep = '-']) {
    // Intl DateFormat는 생성 시 패턴을 고정하므로 sep만 바꾸려면 새 인스턴스가 필요.
    // sep가 기본 '-'면 캐시된 포맷 써도 되지만, 커스텀 지원 위해 매번 생성.
    final df = DateFormat('yyyy${sep}MM${sep}dd');
    return df.format(this);
  }

  /// "2025-01-31 13:45"
  String ymdHm() => _KwDateFormats.ymdHm.format(this);
}

/// 관용적 문자열 → DateTime?
/// 허용 순서:
///   1) null/empty => null
///   2) DateTime.tryParse (ISO-8601 등 표준)
///   3) 'yyyy-MM-dd HH:mm'
///   4) 'yyyy-MM-dd'
///
/// 실패하면 null
DateTime? tryParseDate(String? v) {
  if (v == null || v.trim().isEmpty) return null;

  final raw = v.trim();

  // 1) Dart 기본 파서 (ISO 8601 등)
  final iso = DateTime.tryParse(raw);
  if (iso != null) return iso;

  // 2) yyyy-MM-dd HH:mm
  try {
    return _KwDateFormats.ymdHm.parseStrict(raw);
  } catch (_) {
    // swallow
  }

  // 3) yyyy-MM-dd
  try {
    return _KwDateFormats.ymd.parseStrict(raw);
  } catch (_) {
    // swallow
  }

  // 4) 실패
  return null;
}
