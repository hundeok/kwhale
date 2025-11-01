// lib/domain/entities/person.dart
//
// Person (엔티티)
// - 고위 인물 기본 스키마 (확장 가능)
// - 현재 로컬 인제스트(KWLocalDS)에서 저장하는 얇은 형태(id,name,org,title)
//   + 우리가 향후 쓸 풍부한 메타(aliases, roles, netWorthKRW 등)를 포함.
// - fromMap()은 둘 다 흡수 가능하게 방어적으로 파싱한다.

import 'dart:convert';

class Person {
  /// kw_person_<hash> 같은 해시 ID
  final String id;

  /// 사람 이름 (표시명)
  final String name;

  /// 소속/기관/회사/정당 등
  final String? org;

  /// 직함/직위 (KWLocalDS가 넣는 'title')
  final String? title;

  /// 별칭/병기명/영문명 등
  final List<String> aliases;

  /// 역할/직군 태그 (예: '국회의원','기업인','연예인'…)
  final List<String> roles;

  /// 추정 순자산(원화). 없으면 null
  final int? netWorthKRW;

  /// UI 프리뷰용: 상위 보유자산 ID 일부만 담아둘 수도 있음
  final List<String> topHoldingsPreview;

  /// 최종 갱신 시각(UTC). 맵에 없으면 epoch(1970...)으로 세팅
  final DateTime updatedAt;

  // ─────────────────────────────
  // 추가: 우리 앱에서만 쓰는 확장 메타
  // ─────────────────────────────

  /// 이 사람이 주로 속한 지역/행정구역 힌트 (검색/필터용)
  /// 예: "서울특별시 강남구"
  final String? regionHint;

  /// 이 사람이 신고한 최신 신고 시점 (ex. "2025-00")
  /// Asset 쪽 declaredPeriod와 맞물리는 필드
  final String? latestDeclaredPeriod;

  /// 이 사람이 가진 자산 레코드 수 (asset count)
  /// 빠른 정렬/필터용. 없으면 null
  final int? assetCount;

  const Person({
    required this.id,
    required this.name,
    required this.updatedAt,
    this.org,
    this.title,
    this.aliases = const <String>[],
    this.roles = const <String>[],
    this.netWorthKRW,
    this.topHoldingsPreview = const <String>[],
    this.regionHint,
    this.latestDeclaredPeriod,
    this.assetCount,
  });

  Person copyWith({
    String? id,
    String? name,
    String? org,
    String? title,
    List<String>? aliases,
    List<String>? roles,
    int? netWorthKRW,
    List<String>? topHoldingsPreview,
    DateTime? updatedAt,
    String? regionHint,
    String? latestDeclaredPeriod,
    int? assetCount,
  }) {
    return Person(
      id: id ?? this.id,
      name: name ?? this.name,
      org: org ?? this.org,
      title: title ?? this.title,
      aliases: aliases ?? this.aliases,
      roles: roles ?? this.roles,
      netWorthKRW: netWorthKRW ?? this.netWorthKRW,
      topHoldingsPreview: topHoldingsPreview ?? this.topHoldingsPreview,
      updatedAt: updatedAt ?? this.updatedAt,
      regionHint: regionHint ?? this.regionHint,
      latestDeclaredPeriod: latestDeclaredPeriod ?? this.latestDeclaredPeriod,
      assetCount: assetCount ?? this.assetCount,
    );
  }

  bool isValid() => id.isNotEmpty && name.isNotEmpty;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'org': org,
        'title': title,
        'aliases': aliases,
        'roles': roles,
        'netWorthKRW': netWorthKRW,
        'topHoldingsPreview': topHoldingsPreview,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        // 새 필드들
        'regionHint': regionHint,
        'latestDeclaredPeriod': latestDeclaredPeriod,
        'assetCount': assetCount,
      };

  String toJson() => json.encode(toMap());

  factory Person.fromMap(Map<String, dynamic> map) {
    // ────────── 공용 헬퍼 ──────────
    String? cleanStr(dynamic v) {
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    }

    List<String> asStringList(dynamic v) {
      if (v == null) return const <String>[];

      // 리스트로 온 경우
      if (v is List) {
        return v
            .map((e) => e?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .toList(growable: false);
      }

      // 콤마로 이어진 문자열로 온 경우
      final s = v.toString().trim();
      if (s.isEmpty) return const <String>[];
      if (s.contains(',')) {
        return s
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false);
      }

      return <String>[s];
    }

    int? asInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      final s = v.toString().trim();
      if (s.isEmpty) return null;
      // "123,456" 같은 경우도 처리
      final clean = s.replaceAll(',', '');
      return int.tryParse(clean);
    }

    /// assetCount 네이밍 변종 흡수
    /// 우선순위: assetCount → assetsCount → asset_count → assets_count
    ///           → holdingCount → holdingsCount → holdings_count
    int? parseAssetCount(Map<String, dynamic> m) {
      const candidates = [
        'assetCount',
        'assetsCount',
        'asset_count',
        'assets_count',
        'holdingCount',
        'holdingsCount',
        'holdings_count',
      ];
      for (final key in candidates) {
        if (m.containsKey(key)) {
          final v = m[key];
          final parsed = asInt(v);
          if (parsed != null) return parsed;
        }
      }
      return null;
    }

    /// updatedAt 변종 파서
    DateTime parseUpdatedAt(Map<String, dynamic> m) {
      const candidates = [
        'updatedAt',
        'updated_at',
        'lastUpdated',
        'lastUpdatedAt',
      ];
      for (final key in candidates) {
        if (!m.containsKey(key)) continue;
        final v = m[key];
        if (v is DateTime) return v.toUtc();
        if (v is String) {
          final parsed = DateTime.tryParse(v)?.toUtc();
          if (parsed != null) return parsed;
        }
      }
      return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    }

    // ────────── 실제 필드 파싱 ──────────

    // id / name 은 필수
    final id = (map['id'] ?? '').toString();
    final name = (map['name'] ?? '').toString();

    // org 변종: org / organization / orgName / dept / department
    final org = cleanStr(
      map['org'] ??
          map['organization'] ??
          map['orgName'] ??
          map['dept'] ??
          map['department'],
    );

    // title 변종: title / position / jobTitle / role / job
    final title = cleanStr(
      map['title'] ??
          map['position'] ??
          map['jobTitle'] ??
          map['role'] ??
          map['job'],
    );

    // aliases 변종: aliases / personAliases / altNames / aka / akaList
    final aliases = asStringList(
      map['aliases'] ??
          map['personAliases'] ??
          map['altNames'] ??
          map['aka'] ??
          map['akaList'],
    );

    // roles 변종: roles / roleTags / personRoles / tags / categories
    final roles = asStringList(
      map['roles'] ??
          map['roleTags'] ??
          map['personRoles'] ??
          map['tags'] ??
          map['categories'],
    );

    // topHoldingsPreview 는 없어도 됨
    final topHoldingsPreview = asStringList(map['topHoldingsPreview']);

    return Person(
      id: id,
      name: name,
      org: org,
      title: title,
      aliases: aliases,
      roles: roles,
      netWorthKRW: asInt(map['netWorthKRW'] ?? map['net_worth_krw']),
      topHoldingsPreview: topHoldingsPreview,
      updatedAt: parseUpdatedAt(map),
      // 새 필드들 (없으면 null로 흡수)
      regionHint: cleanStr(map['regionHint'] ?? map['region_hint']),
      latestDeclaredPeriod:
          cleanStr(map['latestDeclaredPeriod'] ?? map['latest_declared_period']),
      // ✅ 여기서 변종 키들 흡수
      assetCount: parseAssetCount(map),
    );
  }

  factory Person.fromJson(String source) =>
      Person.fromMap(json.decode(source) as Map<String, dynamic>);

  @override
  String toString() =>
      'Person(id:$id, name:$name, org:$org, title:$title, region:$regionHint)';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! Person) return false;

    return other.id == id &&
        other.name == name &&
        other.org == org &&
        other.title == title &&
        _listEq(other.aliases, aliases) &&
        _listEq(other.roles, roles) &&
        other.netWorthKRW == netWorthKRW &&
        _listEq(other.topHoldingsPreview, topHoldingsPreview) &&
        other.regionHint == regionHint &&
        other.latestDeclaredPeriod == latestDeclaredPeriod &&
        other.assetCount == assetCount &&
        other.updatedAt.millisecondsSinceEpoch ==
            updatedAt.millisecondsSinceEpoch;
  }

  @override
  int get hashCode => Object.hash(
        id,
        name,
        org,
        title,
        _listHash(aliases),
        _listHash(roles),
        netWorthKRW,
        _listHash(topHoldingsPreview),
        regionHint,
        latestDeclaredPeriod,
        assetCount,
        updatedAt.millisecondsSinceEpoch,
      );

  // ────────── static helpers ──────────
  static bool _listEq(List a, List b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static int _listHash(List l) {
    var h = 0;
    for (final e in l) {
      h = Object.hash(h, e);
    }
    return h;
  }
}
