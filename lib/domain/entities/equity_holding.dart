// lib/domain/entities/equity_holding.dart
//
// Holding (엔티티 / bridge)
// - 현재 덤프(Hive)가 넣는 "가벼운" 형태도 먹고
// - 나중에 사람별 스냅샷(가치, 비중, 출처, 기준일)도 같은 클래스로 먹게 한 버전
// - ⚠️ Asset / Person 과 1:N 관계일 수 있다는 걸 전제로 함
//
// 이번판 추가:
// - assetKind          : asset 쪽에서 못박은 표준축 그대로 들고옴 (deposit / security / ...)
// - includeInTotal     : 채무 계열은 false로 넘어오게 해서 합계에서 한 번에 거를 수 있게
// - declaredPeriod     : "2025-00" 같은 신고 기준시점
// - personKey          : ingest 에서 name|org|title 해시로 만든 키가 있을 때 받는 자리
//
// by dorabang 🐸

import 'dart:convert';

class Holding {
  // ─────────────────────────────────────────
  // 1) 필수 (지금 덤프에도 항상 있는 것들)
  // ─────────────────────────────────────────

  /// holding 고유 ID
  /// 예: hash(assetId|name|shares) 혹은 kw_holding_xxx
  final String id;

  /// 이 홀딩이 속한 자산
  /// 예: 부동산 자산에 딸린 지분, 증권/코인 자산 아래 종목 리스트
  final String assetId;

  /// 표시 이름 (종목명 / 자산명 / 코인심볼 등)
  final String name;

  /// 수량
  final int shares;

  // ─────────────────────────────────────────
  // 2) 선택 (사람별 스냅샷 / 리포트에서만 나오는 애들)
  // ─────────────────────────────────────────

  /// 이 홀딩이 "사람 기준"으로 나왔을 때만 채운다.
  final String? personId;

  /// ingest 에서 만든 표준 사람 키 (name|org|title 해시)
  final String? personKey;

  /// 평가금액(KRW)
  final int? valueKRW;

  /// 단가(KRW)
  final int? unitPriceKRW;

  /// 보유 포트폴리오 내 비중 (0~100)
  final double? pct;

  /// 데이터 출처 설명
  final String? source;

  /// 원본 신고서/filing ID (있으면)
  final String? sourceFilingId;

  /// 이 데이터가 기준으로 삼는 날짜
  final DateTime? asOfDate;

  /// 우리가 이 행을 ingest 한 시각
  final DateTime? ingestedAt;

  /// 원본 자산의 타입 힌트 (UI가 뱃지 달 때 사용)
  final String? assetTypeHint;

  /// 원본 자산의 detail/address 같은 것 한 줄
  final String? assetDetailHint;

  /// 원본/수집 시스템 이름
  final String? sourceSystem;

  /// ✅ 이번 구조: 자산 표준축 그대로 들고오기
  /// ex) deposit, security, digital_asset, liability,
  ///     real_estate_land, real_estate_building, other ...
  final String? assetKind;

  /// ✅ "채무 빼고 합계"를 홀딩 레벨에서도 맞추고 싶을 때
  /// - 명시 안 되면 true
  /// - assetKind == 'liability' 면 false 로 본다
  final bool includeInTotal;

  /// ✅ 신고 기준 시점(자산이랑 맞춰주기)
  /// 예: "2025-00", "2024-12"
  final String? declaredPeriod;

  const Holding({
    // 필수
    required this.id,
    required this.assetId,
    required this.name,
    required this.shares,
    // 선택
    this.personId,
    this.personKey,
    this.valueKRW,
    this.unitPriceKRW,
    this.pct,
    this.source,
    this.sourceFilingId,
    this.asOfDate,
    this.ingestedAt,
    this.assetTypeHint,
    this.assetDetailHint,
    this.sourceSystem,
    this.assetKind,
    this.includeInTotal = true,
    this.declaredPeriod,
  });

  // ─────────────────────────────────────────
  // copyWith
  // ─────────────────────────────────────────
  Holding copyWith({
    String? id,
    String? assetId,
    String? name,
    int? shares,
    String? personId,
    String? personKey,
    int? valueKRW,
    int? unitPriceKRW,
    double? pct,
    String? source,
    String? sourceFilingId,
    DateTime? asOfDate,
    DateTime? ingestedAt,
    String? assetTypeHint,
    String? assetDetailHint,
    String? sourceSystem,
    String? assetKind,
    bool? includeInTotal,
    String? declaredPeriod,
  }) {
    return Holding(
      id: id ?? this.id,
      assetId: assetId ?? this.assetId,
      name: name ?? this.name,
      shares: shares ?? this.shares,
      personId: personId ?? this.personId,
      personKey: personKey ?? this.personKey,
      valueKRW: valueKRW ?? this.valueKRW,
      unitPriceKRW: unitPriceKRW ?? this.unitPriceKRW,
      pct: pct ?? this.pct,
      source: source ?? this.source,
      sourceFilingId: sourceFilingId ?? this.sourceFilingId,
      asOfDate: asOfDate ?? this.asOfDate,
      ingestedAt: ingestedAt ?? this.ingestedAt,
      assetTypeHint: assetTypeHint ?? this.assetTypeHint,
      assetDetailHint: assetDetailHint ?? this.assetDetailHint,
      sourceSystem: sourceSystem ?? this.sourceSystem,
      assetKind: assetKind ?? this.assetKind,
      includeInTotal: includeInTotal ?? this.includeInTotal,
      declaredPeriod: declaredPeriod ?? this.declaredPeriod,
    );
  }

  // ─────────────────────────────────────────
  // 유효성 체크
  // ─────────────────────────────────────────
  bool isValid() {
    if (id.isEmpty) return false;
    if (assetId.isEmpty) return false;
    if (name.isEmpty) return false;
    if (shares < 0) return false;
    if (pct != null && (pct! < 0.0 || pct! > 100.0)) return false;
    return true;
  }

  // ─────────────────────────────────────────
  // toMap (Hive/JSON 용)
  // ─────────────────────────────────────────
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'assetId': assetId,
      'name': name,
      'shares': shares,
      'personId': personId,
      'personKey': personKey,
      'valueKRW': valueKRW,
      'unitPriceKRW': unitPriceKRW,
      'pct': pct,
      'source': source,
      'sourceFilingId': sourceFilingId,
      'asOfDate': asOfDate?.toUtc().toIso8601String(),
      'ingestedAt': ingestedAt?.toUtc().toIso8601String(),
      'assetTypeHint': assetTypeHint,
      'assetDetailHint': assetDetailHint,
      'sourceSystem': sourceSystem,
      // 새 필드
      'assetKind': assetKind,
      'includeInTotal': includeInTotal,
      'declaredPeriod': declaredPeriod,
    };
  }

  String toJson() => json.encode(toMap());

  // ─────────────────────────────────────────
  // fromMap (느슨하게)
  // ─────────────────────────────────────────
  factory Holding.fromMap(Map<String, dynamic> map) {
    int? asInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      final s = v.toString().replaceAll(',', '').trim();
      if (s.isEmpty) return null;
      return int.tryParse(s);
    }

    double? asDouble(dynamic v) {
      if (v == null) return null;
      if (v is double) return v;
      if (v is num) return v.toDouble();
      final s = v.toString().replaceAll('%', '').trim();
      if (s.isEmpty) return null;
      return double.tryParse(s);
    }

    DateTime? asDate(dynamic v) {
      if (v == null) return null;
      if (v is DateTime) return v.toUtc();
      if (v is String) {
        final parsed = DateTime.tryParse(v);
        if (parsed != null) return parsed.toUtc();
      }
      return null;
    }

    String? asStr(dynamic v) {
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    }

    // 필수
    final id = (map['id'] ?? '').toString();
    final assetId = (map['assetId'] ?? '').toString();
    final name = (map['name'] ?? '').toString();
    final shares = asInt(map['shares']) ?? 0;

    // assetKind 다양한 이름으로 올 수 있음
    final String? rawAssetKind = (() {
      final v = map['assetKind'] ??
          map['asset_kind'] ??
          map['stdKind'] ??
          map['kind'];
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    })();

    // includeInTotal 기본값 계산
    bool resolveIncludeInTotal() {
      if (map.containsKey('includeInTotal')) {
        final v = map['includeInTotal'];
        if (v is bool) return v;
        if (v is num) return v != 0;
        if (v is String) return v.toLowerCase() == 'true';
      }
      // assetKind 가 liability 면 자동으로 false
      if ((rawAssetKind ?? '').toLowerCase() == 'liability') {
        return false;
      }
      return true;
    }

    // declaredPeriod 흡수
    String? resolveDeclaredPeriod() {
      final raw = asStr(map['declaredPeriod']);
      if (raw != null && raw.isNotEmpty) return raw;

      // 없으면 asOfDate 기준으로 만들어줄 수도 있음
      final dt = asDate(map['asOfDate']);
      if (dt != null) {
        final y = dt.year.toString().padLeft(4, '0');
        return '$y-00';
      }
      return null;
    }

    return Holding(
      id: id,
      assetId: assetId,
      name: name,
      shares: shares,
      personId: asStr(map['personId']),
      personKey: asStr(map['personKey']),
      valueKRW: asInt(map['valueKRW']),
      unitPriceKRW: asInt(map['unitPriceKRW']),
      pct: asDouble(map['pct']),
      source: asStr(map['source']),
      sourceFilingId: asStr(map['sourceFilingId']),
      asOfDate: asDate(map['asOfDate']),
      ingestedAt: asDate(map['ingestedAt']),
      assetTypeHint: asStr(map['assetTypeHint']),
      assetDetailHint: asStr(map['assetDetailHint']),
      sourceSystem: asStr(map['sourceSystem']),
      assetKind: rawAssetKind,
      includeInTotal: resolveIncludeInTotal(),
      declaredPeriod: resolveDeclaredPeriod(),
    );
  }

  factory Holding.fromJson(String s) =>
      Holding.fromMap(json.decode(s) as Map<String, dynamic>);

  // ─────────────────────────────────────────
  // 디버그
  // ─────────────────────────────────────────
  @override
  String toString() {
    return 'Holding('
        'id:$id, assetId:$assetId, name:$name, shares:$shares, '
        'personId:$personId, personKey:$personKey, valueKRW:$valueKRW, '
        'pct:$pct, assetKind:$assetKind, includeInTotal:$includeInTotal, '
        'declaredPeriod:$declaredPeriod'
        ')';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Holding &&
        other.id == id &&
        other.assetId == assetId &&
        other.name == name &&
        other.shares == shares &&
        other.personId == personId &&
        other.personKey == personKey &&
        other.valueKRW == valueKRW &&
        other.unitPriceKRW == unitPriceKRW &&
        other.pct == pct &&
        other.source == source &&
        other.sourceFilingId == sourceFilingId &&
        _dateEq(other.asOfDate, asOfDate) &&
        _dateEq(other.ingestedAt, ingestedAt) &&
        other.assetTypeHint == assetTypeHint &&
        other.assetDetailHint == assetDetailHint &&
        other.sourceSystem == sourceSystem &&
        other.assetKind == assetKind &&
        other.includeInTotal == includeInTotal &&
        other.declaredPeriod == declaredPeriod;
  }

  @override
  int get hashCode => Object.hash(
        id,
        assetId,
        name,
        shares,
        personId,
        personKey,
        valueKRW,
        unitPriceKRW,
        pct,
        source,
        sourceFilingId,
        asOfDate?.millisecondsSinceEpoch,
        ingestedAt?.millisecondsSinceEpoch,
        assetTypeHint,
        assetDetailHint,
        sourceSystem,
        assetKind,
        includeInTotal,
        declaredPeriod,
      );

  // ─────────────────────────────────────────
  // 내부 헬퍼
  // ─────────────────────────────────────────
  static bool _dateEq(DateTime? a, DateTime? b) {
    if (a == null && b == null) return true;
    if (a == null || b == null) return false;
    return a.millisecondsSinceEpoch == b.millisecondsSinceEpoch;
  }
}
