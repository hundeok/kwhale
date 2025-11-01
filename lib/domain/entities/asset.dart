// lib/domain/entities/asset.dart
//
// Asset (공직자 재산신고 기반 엔티티)
//
// kw_local_ds 가 Hive에 넣는 필드랑 1:1로 맞춘 버전에
// 우리가 이번 구조에서 "필수로 있어야 한다"고 한 필드들을
// backwards-compatible 하게 얹은 확장판.
//
// ───────────────────────────────────────────────────────────
// [기존 필수 필드 - 절대 유지]
//  id            : 자산 고유 ID (해시)
//  filingId      : 어떤 신고서(필링)에 속한 자산인지
//  typeName      : 원문 자산 타입 (ex. building / land / stock ... 문자열)
//  subType       : 서브타입(원문 유지, 없을 수도 있음)
//  detail        : 상세 설명 (주소/종목명 등)
//  valuation     : 평가금액 (KRW, 음수 캡된 상태로 들어옴)
//  owner         : 소유자 구분 (본인/배우자/... 문자열)
//  difference    : 전년 대비 증감액 KRW
//  address       : 주소 문자열(부동산일 경우 등)
//  latitude/lng  : 위치 좌표 (부동산일 경우 등)
//  updatedAt     : 마지막 갱신시각(없으면 Epoch)
//
// ───────────────────────────────────────────────────────────
// [이번에 추가한 필드 - 앱 표준]
//  personId        : 이 자산을 가진 사람(=신고자) 참조. 없으면 '' 로 흡수
//  declaredPeriod  : 신고 시점 (예: "2025-00", "2024-12"), 없으면 "0000-00"
//  locationId      : 행정구역 ID
//  category        : 예전부터 쓰던 앱 쪽 카테고리(구버전용 fallback)
//  assetKind       : 이번에 못박은 표준 6~7축(deposit/security/digital_asset/...)
//  includeInTotal  : 대시보드/파이차트 합계에 넣을지 여부 (liability → false)
//
// ───────────────────────────────────────────────────────────
// [⚠️ DS에서 이미 넣는 필드 - 도메인에 올려둔다]
//  ownerId         : ingest 시점에 넣는 실제 소유자 id
//
// ───────────────────────────────────────────────────────────
// [⚠️ 옵션 레이어 - geo 원본 통째로 받기]
//  geo             : map['geo'] 또는 map['geoProperty']가 통으로 올 경우 보관
//

class Asset {
  // ─────────────────────────────
  // 1) 원래부터 있던 필드
  // ─────────────────────────────
  final String id;
  final String filingId;
  final String typeName;
  final String? subType;
  final String? detail;
  final int valuation;
  final String owner;
  final int difference;
  final String? address;
  final double? latitude;
  final double? longitude;
  final DateTime updatedAt;

  // ─────────────────────────────
  // 2) 이번 구조에서 추가한 필드
  // ─────────────────────────────

  /// 이 자산을 신고/보유한 사람
  final String personId;

  /// 신고 시점 (YYYY-MM 또는 YYYY-00)
  final String declaredPeriod;

  /// 행정구역 ID
  final String? locationId;

  /// (구버전) 앱 표준화 자산 카테고리
  /// 이제는 assetKind 가 있으면 그걸 우선 보고, 이건 폴백.
  final String category;

  /// ingest 시점에 따로 넣어주는 소유자 id
  final String? ownerId;

  /// geo 전체를 통째로 보관
  final Map<String, dynamic>? geo;

  /// ✅ 이번판 표준 축
  /// 예: deposit / security / digital_asset / liability /
  ///     real_estate_land / real_estate_building / other ...
  final String? assetKind;

  /// ✅ "채무 빼고 합계" 룰을 위한 플래그
  /// - 명시 안 되어 있으면 (null) → true 로 본다
  /// - 표준축이 liability 면 무조건 false
  final bool includeInTotal;

  const Asset({
    // 원래 필드
    required this.id,
    required this.filingId,
    required this.typeName,
    required this.subType,
    required this.detail,
    required this.valuation,
    required this.owner,
    required this.difference,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.updatedAt,
    // 새 필드
    required this.personId,
    required this.declaredPeriod,
    required this.locationId,
    required this.category,
    this.ownerId,
    this.geo,
    this.assetKind,
    this.includeInTotal = true,
  });

  Asset copyWith({
    String? id,
    String? filingId,
    String? typeName,
    String? subType,
    String? detail,
    int? valuation,
    String? owner,
    int? difference,
    String? address,
    double? latitude,
    double? longitude,
    DateTime? updatedAt,
    String? personId,
    String? declaredPeriod,
    String? locationId,
    String? category,
    String? ownerId,
    Map<String, dynamic>? geo,
    String? assetKind,
    bool? includeInTotal,
  }) {
    return Asset(
      id: id ?? this.id,
      filingId: filingId ?? this.filingId,
      typeName: typeName ?? this.typeName,
      subType: subType ?? this.subType,
      detail: detail ?? this.detail,
      valuation: valuation ?? this.valuation,
      owner: owner ?? this.owner,
      difference: difference ?? this.difference,
      address: address ?? this.address,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      updatedAt: updatedAt ?? this.updatedAt,
      personId: personId ?? this.personId,
      declaredPeriod: declaredPeriod ?? this.declaredPeriod,
      locationId: locationId ?? this.locationId,
      category: category ?? this.category,
      ownerId: ownerId ?? this.ownerId,
      geo: geo ?? this.geo,
      assetKind: assetKind ?? this.assetKind,
      includeInTotal: includeInTotal ?? this.includeInTotal,
    );
  }

  // ─────────────────────────────────
  // 직렬화
  // ─────────────────────────────────
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'filingId': filingId,
      'type': typeName,
      'typeName': typeName,
      'subType': subType,
      'detail': detail,
      'valuation': valuation,
      'owner': owner,
      'difference': difference,
      'address': address,
      'latitude': latitude,
      'longitude': longitude,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'personId': personId,
      'declaredPeriod': declaredPeriod,
      'locationId': locationId,
      'category': category,
      'ownerId': ownerId,
      'geo': geo,
      // 새 필드
      'assetKind': assetKind,
      'includeInTotal': includeInTotal,
    };
  }

  factory Asset.fromMap(Map<String, dynamic> map) {
    // updatedAt 파싱
    final rawUpdatedAt = map['updatedAt'];
    final DateTime parsedUpdatedAt = switch (rawUpdatedAt) {
      DateTime dt => dt.toUtc(),
      String s => DateTime.tryParse(s)?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      _ => DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    };

    // type / typeName 통합
    final String rawType =
        (map['type'] ?? map['typeName'] ?? '').toString().trim();

    // 카테고리 없으면 typeName으로 fallback
    final String normalizedCategory =
        (map['category'] ?? '').toString().trim().isNotEmpty
            ? (map['category'] ?? '').toString().trim()
            : rawType;

    // latitude / longitude 는 문자열로 들어올 수도 있음
    double? toDouble(dynamic v) {
      if (v is num) return v.toDouble();
      if (v is String && v.trim().isNotEmpty) {
        return double.tryParse(v.trim());
      }
      return null;
    }

    String? normalizeNullableStr(dynamic v) {
      final s = (v ?? '').toString().trim();
      if (s.isEmpty) return null;
      return s;
    }

    // declaredPeriod 자동 생성
    String makePeriodFromDate(DateTime dt) {
      final y = dt.toUtc().year.toString().padLeft(4, '0');
      return '$y-00';
    }

    String autoDeclaredPeriod() {
      // 1) 명시된 값
      final raw = (map['declaredPeriod'] ?? '').toString().trim();
      if (raw.isNotEmpty) return raw;

      // 2) registeredDate / declaredDate
      final regRaw = map['registeredDate'] ?? map['declaredDate'];
      if (regRaw is DateTime) {
        return makePeriodFromDate(regRaw);
      }
      if (regRaw is String && regRaw.trim().isNotEmpty) {
        final dt = DateTime.tryParse(regRaw.trim());
        if (dt != null) return makePeriodFromDate(dt);
      }

      // 3) filingRegisteredDate / filingDate
      final regAlt = map['filingRegisteredDate'] ?? map['filingDate'];
      if (regAlt is DateTime) {
        return makePeriodFromDate(regAlt);
      }
      if (regAlt is String && regAlt.trim().isNotEmpty) {
        final dt = DateTime.tryParse(regAlt.trim());
        if (dt != null) return makePeriodFromDate(dt);
      }

      // 4) updatedAt
      if (parsedUpdatedAt.millisecondsSinceEpoch > 0) {
        return makePeriodFromDate(parsedUpdatedAt);
      }

      // 5) 최종
      return '0000-00';
    }

    // geo 전체 흡수
    Map<String, dynamic>? extractGeo(Map<String, dynamic> m) {
      final g = m['geo'] ?? m['geoProperty'];
      if (g is Map) {
        return g.cast<String, dynamic>();
      }
      return null;
    }

    // 새 표준축
    final String? rawAssetKind = (() {
      // 여러 이름으로 올 가능성까지 흡수
      final v = map['assetKind'] ??
          map['asset_kind'] ??
          map['asset_kind_id'] ??
          map['stdKind'];
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    })();

    // includeInTotal 기본값
    bool resolveIncludeInTotal() {
      // 1) 명시돼 있으면 그거
      if (map.containsKey('includeInTotal')) {
        final v = map['includeInTotal'];
        if (v is bool) return v;
        if (v is num) return v != 0;
        if (v is String) return v.toLowerCase() == 'true';
      }
      // 2) assetKind 가 liability 면 무조건 false
      if ((rawAssetKind ?? '').toLowerCase() == 'liability') {
        return false;
      }
      // 3) 그 외는 기본 true
      return true;
    }

    return Asset(
      id: (map['id'] ?? '').toString(),
      filingId: (map['filingId'] ?? '').toString(),
      typeName: rawType,
      subType: (() {
        final v = map['subType'];
        if (v == null) return null;
        final s = v.toString().trim();
        return s.isEmpty ? null : s;
      })(),
      detail: (() {
        final v = map['detail'];
        if (v == null) return null;
        final s = v.toString().trim();
        return s.isEmpty ? null : s;
      })(),
      valuation: (map['valuation'] is num)
          ? (map['valuation'] as num).toInt()
          : int.tryParse('${map['valuation']}') ?? 0,
      owner: (map['owner'] ?? '').toString(),
      difference: (map['difference'] is num)
          ? (map['difference'] as num).toInt()
          : int.tryParse('${map['difference']}') ?? 0,
      address: (() {
        final v = map['address'];
        if (v == null) return null;
        final s = v.toString().trim();
        return s.isEmpty ? null : s;
      })(),
      latitude: toDouble(map['latitude'] ?? map['lat']),
      longitude: toDouble(map['longitude'] ?? map['lng']),
      updatedAt: parsedUpdatedAt,
      personId: (map['personId'] ?? '').toString(),
      declaredPeriod: autoDeclaredPeriod(),
      locationId: normalizeNullableStr(map['locationId']),
      category: normalizedCategory,
      ownerId: normalizeNullableStr(map['ownerId']),
      geo: extractGeo(map),
      assetKind: rawAssetKind,
      includeInTotal: resolveIncludeInTotal(),
    );
  }

  @override
  String toString() {
    return 'Asset(id:$id, filingId:$filingId, type:$typeName, category:$category, assetKind:$assetKind, includeInTotal:$includeInTotal, detail:$detail, valuation:$valuation, owner:$owner, personId:$personId, declaredPeriod:$declaredPeriod)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Asset &&
        other.id == id &&
        other.filingId == filingId &&
        other.typeName == typeName &&
        other.subType == subType &&
        other.detail == detail &&
        other.valuation == valuation &&
        other.owner == owner &&
        other.difference == difference &&
        other.address == address &&
        other.latitude == latitude &&
        other.longitude == longitude &&
        other.personId == personId &&
        other.declaredPeriod == declaredPeriod &&
        other.locationId == locationId &&
        other.category == category &&
        other.ownerId == ownerId &&
        other.updatedAt.millisecondsSinceEpoch ==
            updatedAt.millisecondsSinceEpoch &&
        other.assetKind == assetKind &&
        other.includeInTotal == includeInTotal;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      filingId,
      typeName,
      subType,
      detail,
      valuation,
      owner,
      difference,
      address,
      latitude,
      longitude,
      personId,
      declaredPeriod,
      locationId,
      category,
      ownerId,
      updatedAt.millisecondsSinceEpoch,
      assetKind,
      includeInTotal,
    );
  }
}
