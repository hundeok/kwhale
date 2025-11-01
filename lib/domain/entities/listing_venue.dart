// ====== lib/domain/entities/listing_venue.dart ======
//
// 거래소/상장/시장 구분 표준화
//
// 목표
// 1) 우리가 지금 쓰는 1차 세트 (NASDAQ/NYSE/KRX/CRYPTO/OTC/UNKNOWN) 는 그대로
// 2) 향후 K-Whale 에서 튀는 비상장/사모/펀드/공공플랫폼도 "family" 로 묶을 수 있게
// 3) enum <-> 값객체 간 왕복 지원
// 4) 문자열 파싱은 관대하게 (code / label / 별칭 / 대소문자 무시)
//
// by dorabang 🐸

import 'package:flutter/foundation.dart';

/// 주요 시장군 (UI / 필터에서 1차로 보일 애들)
enum ListingVenueFamily {
  us,        // 미국계 (NASDAQ/NYSE/AMEX/CBOE 포함)
  kr,        // 한국 KRX 계열
  crypto,    // 거래소형 크립토
  otc,       // 장외/비상장
  fund,      // 펀드/ETF 성 상품 (플랫폼이 거래소가 아닐 수도 있음)
  gov,       // 공적/공공 플랫폼 (입찰, 공매, 공공자산 등)
  other,     // 기타
  unknown,   // 모름
}

/// 거래소/상장 구분 (미국 4대, KRX, CRYPTO, OFFMARKET, UNKNOWN)
/// - "값 객체" 버전: 코드/라벨 둘 다 들고 다니고 싶을 때
@immutable
class ListingVenueType {
  final String code;   // 내부 코드
  final String label;  // 사용자용 라벨
  final ListingVenueFamily family;

  const ListingVenueType._(this.code, this.label, this.family);

  // ─────────────────────────────────────────
  // 메이저들
  // ─────────────────────────────────────────
  static const nasdaq    = ListingVenueType._('nasdaq',    'NASDAQ', ListingVenueFamily.us);
  static const nyse      = ListingVenueType._('nyse',      'NYSE',   ListingVenueFamily.us);
  static const amex      = ListingVenueType._('amex',      'AMEX',   ListingVenueFamily.us);
  static const cboe      = ListingVenueType._('cboe',      'CBOE',   ListingVenueFamily.us);

  // 한국
  static const krx       = ListingVenueType._('krx',       'KRX',    ListingVenueFamily.kr);

  // 크립토
  static const crypto    = ListingVenueType._('crypto',    'CRYPTO', ListingVenueFamily.crypto);

  // 장외/비상장
  static const offmarket = ListingVenueType._('offmarket', 'OFF-MARKET', ListingVenueFamily.otc);

  // 공공/정부형 (재산공개에서 가끔 나오는 공공매각 플랫폼 같은 거 흡수용)
  static const gov       = ListingVenueType._('gov',       'GOV',    ListingVenueFamily.gov);

  // 펀드/투자조합/플랫폼 (ETF가 아닌, “상품 플랫폼” 계열이 들어올 때)
  static const fund      = ListingVenueType._('fund',      'FUND',   ListingVenueFamily.fund);

  // 모름
  static const unknown   = ListingVenueType._('unknown',   'UNKNOWN', ListingVenueFamily.unknown);

  static const values = <ListingVenueType>[
    nasdaq,
    nyse,
    amex,
    cboe,
    krx,
    crypto,
    offmarket,
    gov,
    fund,
    unknown,
  ];

  /// 문자열을 관대한 규칙으로 파싱 (code/label/별칭 모두 허용)
  static ListingVenueType tryParse(String? s) {
    if (s == null || s.isEmpty) return unknown;
    final key = s.trim().toLowerCase();

    // 1) 코드/라벨 직접 매칭
    for (final v in values) {
      if (v.code == key || v.label.toLowerCase() == key) {
        return v;
      }
    }

    // 2) 레거시/별칭 대응
    switch (key) {
      // 미국/ETF 등 흔한 표기
      case 'us':
      case 'usa':
        return nasdaq;
      case 'arca':
      case 'nysearca':
        return nyse;
      case 'nasdaqgs':
      case 'nasdaqgm':
      case 'nasdaqcm':
        return nasdaq;

      // 한국 거래소
      case 'kr':
      case 'korea':
      case 'kospi':
      case 'kosdaq':
      case 'konex':
      case 'krx':
        return krx;

      // 크립토
      case 'coin':
      case 'crypto':
      case 'cfx':
        return crypto;

      // 장외/비상장
      case 'otc':
      case 'pink':
      case 'off':
      case 'offmarket':
      case 'pinksheet':
        return offmarket;

      // 공공/정부
      case 'gov':
      case 'public':
      case 'public-asset':
        return gov;

      // 펀드/플랫폼
      case 'fund':
      case 'funds':
      case 'pe':
      case 'reits':
        return fund;
    }

    return unknown;
  }

  /// 직렬화용
  Map<String, dynamic> toMap() => {
        'code': code,
        'label': label,
        'family': family.name,
      };

  /// 역직렬화용
  factory ListingVenueType.fromMap(Map<String, dynamic> map) {
    final famName = (map['family'] ?? '').toString();
    final family = ListingVenueFamily.values.firstWhere(
      (f) => f.name == famName,
      orElse: () => ListingVenueFamily.unknown,
    );

    // 코드 우선
    final code = (map['code'] ?? '').toString();
    if (code.isNotEmpty) {
      final parsed = ListingVenueType.tryParse(code);
      if (parsed != ListingVenueType.unknown) return parsed;
    }

    // 라벨도 허용
    final label = (map['label'] ?? '').toString();
    if (label.isNotEmpty) {
      final parsed = ListingVenueType.tryParse(label);
      if (parsed != ListingVenueType.unknown) return parsed;
    }

    // 그래도 모르겠으면 family만 세팅된 unknown
    return ListingVenueType._('unknown', 'UNKNOWN', family);
  }

  @override
  String toString() => label;
}

/// enum 기반 주 사용 타입 (스위치/직렬화 등에 용이)
enum ListingVenue {
  nasdaq,
  nyse,
  amex,
  cboe,
  krx,
  crypto,
  offmarket,
  gov,
  fund,
  unknown;

  /// 짧은 코드 (직렬화/저장에 사용)
  String get code => switch (this) {
        ListingVenue.nasdaq    => 'nasdaq',
        ListingVenue.nyse      => 'nyse',
        ListingVenue.amex      => 'amex',
        ListingVenue.cboe      => 'cboe',
        ListingVenue.krx       => 'krx',
        ListingVenue.crypto    => 'crypto',
        ListingVenue.offmarket => 'offmarket',
        ListingVenue.gov       => 'gov',
        ListingVenue.fund      => 'fund',
        ListingVenue.unknown   => 'unknown',
      };

  /// 사람용 라벨
  String get label => switch (this) {
        ListingVenue.nasdaq    => 'NASDAQ',
        ListingVenue.nyse      => 'NYSE',
        ListingVenue.amex      => 'AMEX',
        ListingVenue.cboe      => 'CBOE',
        ListingVenue.krx       => 'KRX',
        ListingVenue.crypto    => 'CRYPTO',
        ListingVenue.offmarket => 'OFF-MARKET',
        ListingVenue.gov       => 'GOV',
        ListingVenue.fund      => 'FUND',
        ListingVenue.unknown   => 'UNKNOWN',
      };

  /// 어떤 큰 시장군인지
  ListingVenueFamily get family => switch (this) {
        ListingVenue.nasdaq    => ListingVenueFamily.us,
        ListingVenue.nyse      => ListingVenueFamily.us,
        ListingVenue.amex      => ListingVenueFamily.us,
        ListingVenue.cboe      => ListingVenueFamily.us,
        ListingVenue.krx       => ListingVenueFamily.kr,
        ListingVenue.crypto    => ListingVenueFamily.crypto,
        ListingVenue.offmarket => ListingVenueFamily.otc,
        ListingVenue.gov       => ListingVenueFamily.gov,
        ListingVenue.fund      => ListingVenueFamily.fund,
        ListingVenue.unknown   => ListingVenueFamily.unknown,
      };

  /// 문자열을 관대한 규칙으로 파싱 (code/label/별칭 모두 허용)
  static ListingVenue tryParse(String? s) {
    if (s == null || s.isEmpty) return ListingVenue.unknown;
    final key = s.trim().toLowerCase();

    // 코드/라벨 직접 매칭
    for (final v in ListingVenue.values) {
      if (v.code == key || v.label.toLowerCase() == key) return v;
    }

    // 레거시/별칭 대응
    switch (key) {
      // 미국/ETF 등 흔한 표기
      case 'us':
      case 'usa':
        return ListingVenue.nasdaq;
      case 'arca':
      case 'nysearca':
        return ListingVenue.nyse;
      case 'nasdaqgs':
      case 'nasdaqgm':
      case 'nasdaqcm':
        return ListingVenue.nasdaq;

      // 한국 거래소
      case 'kr':
      case 'korea':
      case 'kospi':
      case 'kosdaq':
      case 'konex':
      case 'krx':
        return ListingVenue.krx;

      // 크립토
      case 'coin':
      case 'crypto':
      case 'cfx':
        return ListingVenue.crypto;

      // 장외/비상장
      case 'otc':
      case 'pink':
      case 'off':
      case 'offmarket':
      case 'pinksheet':
        return ListingVenue.offmarket;

      // 공공/정부
      case 'gov':
      case 'public':
      case 'public-asset':
        return ListingVenue.gov;

      // 펀드/플랫폼
      case 'fund':
      case 'funds':
      case 'pe':
      case 'reits':
        return ListingVenue.fund;
    }
    return ListingVenue.unknown;
  }

  /// 값 객체로 변환 (UI나 외부로 던질 때)
  ListingVenueType toType() => switch (this) {
        ListingVenue.nasdaq    => ListingVenueType.nasdaq,
        ListingVenue.nyse      => ListingVenueType.nyse,
        ListingVenue.amex      => ListingVenueType.amex,
        ListingVenue.cboe      => ListingVenueType.cboe,
        ListingVenue.krx       => ListingVenueType.krx,
        ListingVenue.crypto    => ListingVenueType.crypto,
        ListingVenue.offmarket => ListingVenueType.offmarket,
        ListingVenue.gov       => ListingVenueType.gov,
        ListingVenue.fund      => ListingVenueType.fund,
        ListingVenue.unknown   => ListingVenueType.unknown,
      };

  /// 역직렬화용 (code/string 기준)
  static ListingVenue fromCode(String? code) => ListingVenue.tryParse(code);
}

/// 편의 확장자: 분류/질의에 사용
extension ListingVenueX on ListingVenue {
  bool get isUS =>
      this == ListingVenue.nasdaq ||
      this == ListingVenue.nyse ||
      this == ListingVenue.amex ||
      this == ListingVenue.cboe;

  bool get isKR => this == ListingVenue.krx;

  bool get isCrypto => this == ListingVenue.crypto;

  bool get isOTC => this == ListingVenue.offmarket;

  bool get isGov => this == ListingVenue.gov;

  bool get isFund => this == ListingVenue.fund;

  /// 상장시장(거래가능) 여부
  /// - 장외/unknown 은 false
  /// - 정부/펀드 계열은 일단 false 로 두고,
  ///   필요하면 화면단에서 따로 허용
  bool get isListed =>
      this != ListingVenue.offmarket &&
      this != ListingVenue.unknown &&
      this != ListingVenue.gov &&
      this != ListingVenue.fund;
}
