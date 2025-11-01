// lib/domain/entities/meta.dart

import 'dart:convert';

/// SeedMeta
/// - 우리가 "이 데이터셋을 ingest했다"는 스냅샷 메타
/// - Hive 한 건에 저장해두고 진단/대시보드에서 그대로 읽어오는 용도
class SeedMeta {
  /// 덤프/데이터셋 버전 (없으면 dataVersion을 대신 넣어도 됨)
  final String version;

  /// 무결성/식별용 짧은 토큰 (없으면 빈 문자열일 수 있음)
  final String datasetHash;

  /// 이 기기에서 실제로 ingest를 완료한 시각(UTC)
  final DateTime bootstrapAt;

  /// 원본 덤프가 만들어진 시각(서버/빌드 기준)
  final DateTime? exportedAt;

  /// 어떤 앱/빌드가 인제스트했는지
  final String? ingestedBy;

  /// 임시 메모
  final String? notes;

  /// 기본 카운트들
  /// 예: {'persons':123, 'assets':456, 'holdings':789, 'filings':321, 'geos':18000}
  final Map<String, int> counts;

  /// 원본 메타를 그대로 들고가고 싶을 때 쓰는 “확장 필드”
  /// 예: { 'dataVersion': '1.0.3', 'exportDate': '2025-10-29T03:48:19Z', 'source': '...' }
  final Map<String, dynamic>? extra;

  const SeedMeta({
    required this.version,
    required this.datasetHash,
    required this.bootstrapAt,
    required this.counts,
    this.exportedAt,
    this.ingestedBy,
    this.notes,
    this.extra,
  });

  SeedMeta copyWith({
    String? version,
    String? datasetHash,
    DateTime? bootstrapAt,
    DateTime? exportedAt,
    String? ingestedBy,
    String? notes,
    Map<String, int>? counts,
    Map<String, dynamic>? extra,
  }) {
    return SeedMeta(
      version: version ?? this.version,
      datasetHash: datasetHash ?? this.datasetHash,
      bootstrapAt: bootstrapAt ?? this.bootstrapAt,
      exportedAt: exportedAt ?? this.exportedAt,
      ingestedBy: ingestedBy ?? this.ingestedBy,
      notes: notes ?? this.notes,
      counts: counts ?? this.counts,
      extra: extra ?? this.extra,
    );
  }

  /// counts 안의 특정 키만 올리고 싶을 때
  SeedMeta bumpCount(String key, [int delta = 1]) {
    final next = Map<String, int>.from(counts);
    next[key] = (next[key] ?? 0) + delta;
    return copyWith(counts: next);
  }

  /// 두 메타가 “같은 덤프냐” 볼 때
  bool isSameDataset(SeedMeta other) {
    // version이 명확하면 그걸로 우선
    if (version.isNotEmpty && other.version.isNotEmpty) {
      return version == other.version;
    }
    // 그게 아니면 hash 비교
    return datasetHash.isNotEmpty && datasetHash == other.datasetHash;
  }

  Map<String, dynamic> toMap() => {
        'version': version,
        'datasetHash': datasetHash,
        'bootstrapAt': bootstrapAt.toUtc().toIso8601String(),
        'exportedAt': exportedAt?.toUtc().toIso8601String(),
        'ingestedBy': ingestedBy,
        'notes': notes,
        'counts': counts,
        if (extra != null) 'extra': extra,
      };

  String toJson() => json.encode(toMap());

  factory SeedMeta.fromMap(Map<String, dynamic> map) {
    // bootstrapAt
    final rawBoot = map['bootstrapAt'];
    final parsedBoot = DateTime.tryParse(rawBoot?.toString() ?? '')?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

    // exportedAt
    final rawExport = map['exportedAt'];
    final parsedExport = rawExport == null
        ? null
        : DateTime.tryParse(rawExport.toString())?.toUtc();

    // counts
    final rawCounts = map['counts'];
    final Map<String, int> safeCounts = {};
    if (rawCounts is Map) {
      rawCounts.forEach((key, value) {
        final k = key.toString();
        if (value is num) {
          safeCounts[k] = value.toInt();
        } else if (value is String) {
          final parsed = int.tryParse(value.replaceAll(',', ''));
          if (parsed != null) safeCounts[k] = parsed;
        }
      });
    }

    // extra (없으면 null)
    Map<String, dynamic>? extra;
    final rawExtra = map['extra'];
    if (rawExtra is Map) {
      extra = Map<String, dynamic>.from(rawExtra);
    }

    return SeedMeta(
      version: (map['version'] ?? '').toString(),
      datasetHash: (map['datasetHash'] ?? '').toString(),
      bootstrapAt: parsedBoot,
      exportedAt: parsedExport,
      ingestedBy: (map['ingestedBy'] ?? '').toString().trim().isEmpty
          ? null
          : (map['ingestedBy'] ?? '').toString(),
      notes: (map['notes'] ?? '').toString().trim().isEmpty
          ? null
          : (map['notes'] ?? '').toString(),
      counts: safeCounts,
      extra: extra,
    );
  }

  factory SeedMeta.fromJson(String source) =>
      SeedMeta.fromMap(json.decode(source) as Map<String, dynamic>);

  // 편의 getter
  int get persons => counts['persons'] ?? 0;
  int get assets => counts['assets'] ?? 0;
  int get holdings => counts['holdings'] ?? 0;
  int get filings => counts['filings'] ?? 0;
  int get geos => counts['geos'] ?? (counts['geo'] ?? 0);

  @override
  String toString() {
    return 'SeedMeta('
        'version:$version, '
        'datasetHash:$datasetHash, '
        'bootstrapAt:$bootstrapAt, '
        'exportedAt:$exportedAt, '
        'ingestedBy:$ingestedBy, '
        'counts:$counts, '
        'extra:$extra'
        ')';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! SeedMeta) return false;
    return version == other.version &&
        datasetHash == other.datasetHash &&
        bootstrapAt.millisecondsSinceEpoch ==
            other.bootstrapAt.millisecondsSinceEpoch &&
        (exportedAt?.millisecondsSinceEpoch ==
            other.exportedAt?.millisecondsSinceEpoch) &&
        ingestedBy == other.ingestedBy &&
        notes == other.notes &&
        _mapEq(counts, other.counts) &&
        _dynamicMapEq(extra, other.extra);
  }

  @override
  int get hashCode => Object.hash(
        version,
        datasetHash,
        bootstrapAt.millisecondsSinceEpoch,
        exportedAt?.millisecondsSinceEpoch,
        ingestedBy,
        notes,
        counts.length,
        extra?.length ?? 0,
      );

  static bool _mapEq(Map<String, int> a, Map<String, int> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }

  static bool _dynamicMapEq(
    Map<String, dynamic>? a,
    Map<String, dynamic>? b,
  ) {
    if (identical(a, b)) return true;
    if (a == null && b == null) return true;
    if (a == null || b == null) return false;
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (!b.containsKey(e.key)) return false;
      final bv = b[e.key];
      final av = e.value;
      if (av is num && bv is num) {
        if (av != bv) return false;
      } else {
        if (av.toString() != bv.toString()) return false;
      }
    }
    return true;
  }
}
