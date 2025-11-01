// lib/domain/entities/filing.dart
//
// Filing과 FilingStub 두 가지를 한 파일에 모은다.
//
// ⚠ 매우 중요:
//
// - FilingStub
//   = "공직자 재산신고서" / "신고서 메타" 같은 로컬 Hive filings 박스의 얇은 Row.
//   = 우리가 ingest할 때 KWLocalDS.bufferParsedRow()에서 넣는 형태랑 1:1.
//   = 필드: id, personId, registeredDate 가 최소.
//   = 여기에 우리가 추가로 쓸 periodKey(YYYY 또는 YYYY-MM) 정도만 더해두면
//     나중에 "2025 신고만 보기" 같은 필터가 죽지 않는다.
//   = ✅ 이번판: personKey / orgName / docNo 도 받아둘 수 있게 확장
//
// - Filing
//   = 뉴스 / 공시 / 리포트 등 '외부 문서 메타데이터'의 리치 엔티티.
//   = title, source(언론사/기관), url, publishedAt 등 상세 정보가 포함.
//   = Hive filings 박스와는 스키마가 완전히 다르다.
//
// 두 개 혼동 금지.
//
// by dorabang 🐸

import 'dart:convert';

/// 재산신고서/등록신고 등 "신고서 메타" 얇은 버전.
/// Hive `filings` 박스에 저장되는 형태와 1:1로 매칭된다.
///
/// 예시 저장 형태:
/// {
///   "id": "kw_filing_2024_xxx",
///   "personId": "kw_person_abc",
///   "personKey": "p:홍길동|000000-0000000|중앙부처",
///   "orgName": "행정안전부",
///   "docNo": "제2024-00123호",
///   "registeredDate": "2024-03-28T00:00:00Z",
///   "periodKey": "2024",
///   "datasetVersion": "kwhale-2024-10-29"
/// }
class FilingStub {
  /// 신고서 ID (ingest 에서 내려온 식별자, 보통 hash(personId|date))
  final String id;

  /// 이 신고서를 낸 사람 (고유 ID)
  final String personId;

  /// 이 신고서를 낸 사람에 대한 느슨한 키
  /// - 사람 엔티티 쪽에서 name|org|title 등으로 만든 해시가 있을 때 저장
  /// - 없으면 null
  final String? personKey;

  /// 기관/소속명
  /// - 신고서 원본이 기관 필드를 줄 때 받는다
  final String? orgName;

  /// 원문 문서번호
  /// - ex) "제2025-00012호"
  final String? docNo;

  /// 실제 신고/제출된 날짜(UTC)
  final DateTime registeredDate;

  /// 필터용 기간 키
  /// - 2025년 전체 → "2025"
  /// - 2025년 3월 → "2025-03"
  /// 원본에 월이 없으면 연도만 만든다.
  final String? periodKey;

  /// 이 신고서가 들어있던 데이터셋 버전
  /// ex) "kwhale-2025-10-29", "gov-open-2024-q2"
  final String? datasetVersion;

  const FilingStub({
    required this.id,
    required this.personId,
    required this.registeredDate,
    this.personKey,
    this.orgName,
    this.docNo,
    this.periodKey,
    this.datasetVersion,
  });

  FilingStub copyWith({
    String? id,
    String? personId,
    String? personKey,
    String? orgName,
    String? docNo,
    DateTime? registeredDate,
    String? periodKey,
    String? datasetVersion,
  }) {
    return FilingStub(
      id: id ?? this.id,
      personId: personId ?? this.personId,
      personKey: personKey ?? this.personKey,
      orgName: orgName ?? this.orgName,
      docNo: docNo ?? this.docNo,
      registeredDate: registeredDate ?? this.registeredDate,
      periodKey: periodKey ?? this.periodKey,
      datasetVersion: datasetVersion ?? this.datasetVersion,
    );
  }

  /// 연도만 같니?
  bool isSameYear(DateTime other) =>
      registeredDate.toUtc().year == other.toUtc().year;

  /// "2025" / "2025-03" 이런 포맷으로 키 만들기
  static String makePeriodKey(DateTime dt, {bool withMonth = false}) {
    final y = dt.toUtc().year.toString().padLeft(4, '0');
    if (!withMonth) return y;
    final m = dt.toUtc().month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'personId': personId,
        if (personKey != null) 'personKey': personKey,
        if (orgName != null) 'orgName': orgName,
        if (docNo != null) 'docNo': docNo,
        'registeredDate': registeredDate.toUtc().toIso8601String(),
        if (periodKey != null) 'periodKey': periodKey,
        if (datasetVersion != null) 'datasetVersion': datasetVersion,
      };

  factory FilingStub.fromMap(Map<String, dynamic> map) {
    final registered = switch (map['registeredDate'] ?? map['date']) {
      DateTime dt => dt.toUtc(),
      String s =>
          DateTime.tryParse(s)?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      _ => DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    };

    // periodKey 없으면 여기서 만들어줌 (연도만)
    final rawPeriod = (map['periodKey'] ?? '').toString().trim();
    final autoPeriod =
        rawPeriod.isEmpty ? makePeriodKey(registered, withMonth: false) : null;

    String? _opt(dynamic v) {
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    }

    return FilingStub(
      id: (map['id'] ?? '').toString(),
      personId: (map['personId'] ?? map['person_id'] ?? '').toString(),
      personKey: _opt(map['personKey'] ?? map['person_key']),
      orgName: _opt(map['orgName'] ?? map['org'] ?? map['organization']),
      docNo: _opt(map['docNo'] ?? map['doc_no'] ?? map['documentNo']),
      registeredDate: registered,
      periodKey: rawPeriod.isNotEmpty ? rawPeriod : autoPeriod,
      datasetVersion: _opt(map['datasetVersion']),
    );
  }

  String toJson() => json.encode(toMap());
  factory FilingStub.fromJson(String s) =>
      FilingStub.fromMap(json.decode(s) as Map<String, dynamic>);

  @override
  String toString() =>
      'FilingStub(id:$id, personId:$personId, registeredDate:$registeredDate, periodKey:$periodKey, org:$orgName, docNo:$docNo)';

  @override
  bool operator ==(Object o) =>
      identical(this, o) ||
      (o is FilingStub &&
          o.id == id &&
          o.personId == personId &&
          o.personKey == personKey &&
          o.orgName == orgName &&
          o.docNo == docNo &&
          o.registeredDate.millisecondsSinceEpoch ==
              registeredDate.millisecondsSinceEpoch &&
          o.periodKey == periodKey &&
          o.datasetVersion == datasetVersion);

  @override
  int get hashCode => Object.hash(
        id,
        personId,
        personKey,
        orgName,
        docNo,
        registeredDate.millisecondsSinceEpoch,
        periodKey,
        datasetVersion,
      );
}

// ----------------------------------------------------------------------
// 리치 Filing
// ----------------------------------------------------------------------

enum FilingType {
  filing, // 공시/신고(정형 문서)
  news, // 뉴스(비정형 기사/보도)
  report, // 리포트/분석 보고서
  other;

  static FilingType? tryParse(String? v) {
    if (v == null || v.isEmpty) return null;
    final key = v.trim().toLowerCase();
    for (final t in FilingType.values) {
      if (t.name.toLowerCase() == key) return t;
    }
    return null;
  }
}

/// Filing (리치 문서 엔티티)
///
/// 목적:
/// - "이 사람이 이런 문서에 등장했다"를 타임라인으로 보여줄 때
/// - 특정 자산(주식, 부동산, 코인) 관련 기사만 뽑을 때
/// - 뉴스/공시를 대시보드에 메타만 뿌릴 때
///
/// 여기서는 다대다를 기본으로 본다:
/// - 여러 명이 한 기사에 같이 등장할 수 있고
/// - 한 기사가 여러 자산에 걸릴 수 있음
///
/// ⚠ 관대 모드:
/// - title / source / url 이 없어도 파싱
/// - publishedAt 이 없으면 registeredDate / createdAt / updatedAt / date / docDate 중
///   가장 그럴듯한 걸로 대체
/// - personId / assetId 단일 필드, snake_case 필드도 리스트로 감싸서 수용
/// - periodKey 없으면 FilingStub 규칙으로 생성
/// - ✅ 이번판: orgName, docNo, personKeys 도 먹는다
class Filing {
  final String id; // 예: 'kw_doc_abc123'
  final FilingType type; // filing/news/report/other

  /// 문서/기사 제목 (없을 수도 있음 → 빈 문자열 허용)
  final String title;

  /// 언론사/기관명 (없을 수도 있음)
  final String source;

  /// 원문 URL (없을 수도 있음)
  final String url;

  /// 요약(옵션)
  final String? summary;

  /// 이 문서가 관련된 사람들 (다수)
  final List<String> personIds;

  /// 이 문서가 관련된 사람 키들 (name|org 기반 해시 등)
  final List<String> personKeys;

  /// 이 문서가 관련된 자산들 (다수)
  final List<String> assetIds;

  /// 태그/카테고리
  final List<String> tags;

  /// 문서가 세상에 나온 시각
  final DateTime publishedAt;

  /// 우리가 수집한 시각
  final DateTime fetchedAt;

  /// 이 리치 Filing 이 어떤 데이터셋/수집 배치에서 왔는지
  /// (stub 이랑 형 맞추기용)
  final String? datasetVersion;

  /// 신고서 기준 연/월 키 (stub 과 동일 개념, 있으면 살려둠)
  final String? periodKey;

  /// 문서에 적힌 기관명 / 부처명 / 법원명 등을 살려두는 필드
  final String? orgName;

  /// 문서번호
  final String? docNo;

  const Filing({
    required this.id,
    required this.type,
    required this.title,
    required this.source,
    required this.url,
    required this.publishedAt,
    required this.fetchedAt,
    this.summary,
    this.personIds = const <String>[],
    this.personKeys = const <String>[],
    this.assetIds = const <String>[],
    this.tags = const <String>[],
    this.datasetVersion,
    this.periodKey,
    this.orgName,
    this.docNo,
  });

  Filing copyWith({
    String? id,
    FilingType? type,
    String? title,
    String? source,
    String? url,
    String? summary,
    List<String>? personIds,
    List<String>? personKeys,
    List<String>? assetIds,
    List<String>? tags,
    DateTime? publishedAt,
    DateTime? fetchedAt,
    String? datasetVersion,
    String? periodKey,
    String? orgName,
    String? docNo,
  }) {
    return Filing(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      source: source ?? this.source,
      url: url ?? this.url,
      summary: summary ?? this.summary,
      personIds: personIds ?? this.personIds,
      personKeys: personKeys ?? this.personKeys,
      assetIds: assetIds ?? this.assetIds,
      tags: tags ?? this.tags,
      publishedAt: publishedAt ?? this.publishedAt,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      datasetVersion: datasetVersion ?? this.datasetVersion,
      periodKey: periodKey ?? this.periodKey,
      orgName: orgName ?? this.orgName,
      docNo: docNo ?? this.docNo,
    );
  }

  bool isValid() =>
      id.isNotEmpty &&
      // 제목/출처/URL 이 비어있어도 허용하지만, 그래도 뭔가 하나는 있어야 한다.
      (title.isNotEmpty || source.isNotEmpty || url.isNotEmpty);

  Map<String, dynamic> toMap() => {
        'id': id,
        'type': type.name,
        'title': title,
        'source': source,
        'url': url,
        'summary': summary,
        'personIds': personIds,
        'personKeys': personKeys,
        'assetIds': assetIds,
        'tags': tags,
        'publishedAt': publishedAt.toUtc().toIso8601String(),
        'fetchedAt': fetchedAt.toUtc().toIso8601String(),
        if (datasetVersion != null) 'datasetVersion': datasetVersion,
        if (periodKey != null) 'periodKey': periodKey,
        if (orgName != null) 'orgName': orgName,
        if (docNo != null) 'docNo': docNo,
      };

  /// ✅ stub 만 있었을 때도 rich 로 올릴 수 있게 하는 헬퍼
  factory Filing.fromStub(FilingStub s, {String? fallbackTitle}) {
    final title = fallbackTitle?.trim().isNotEmpty == true
        ? fallbackTitle!.trim()
        : '공직자 재산신고서';
    return Filing(
      id: s.id,
      type: FilingType.filing,
      title: title,
      source: s.orgName ?? '',
      url: '',
      publishedAt: s.registeredDate,
      fetchedAt: s.registeredDate,
      personIds: <String>[s.personId],
      personKeys: s.personKey != null ? <String>[s.personKey!] : const <String>[],
      assetIds: const <String>[],
      tags: const <String>[],
      datasetVersion: s.datasetVersion,
      periodKey: s.periodKey ?? FilingStub.makePeriodKey(s.registeredDate),
      orgName: s.orgName,
      docNo: s.docNo,
    );
  }

  factory Filing.fromMap(Map<String, dynamic> map) {
    List<String> _list(dynamic v) {
      if (v is List) {
        return v
            .map((e) => e?.toString() ?? '')
            .where((e) => e.isNotEmpty)
            .toList(growable: false);
      }
      // 구버전에서 단일 personId/assetId 로 오면 여기서 감싼다
      if (v is String && v.trim().isNotEmpty) {
        return <String>[v.trim()];
      }
      return const <String>[];
    }

    String? _pickSummary(Map<String, dynamic> m) {
      const candidates = [
        'summary',
        'description',
        'abstract',
        'excerpt',
        'content',
        'body',
      ];
      for (final key in candidates) {
        final s = (m[key] ?? '').toString().trim();
        if (s.isNotEmpty) return s;
      }
      return null;
    }

    // 타입은 없으면 other
    final typeParsed =
        FilingType.tryParse(map['type']?.toString()) ?? FilingType.other;

    // publishedAt/fetchedAt 관대 파싱
    DateTime _parseDate(dynamic cand) {
      switch (cand) {
        case DateTime dt:
          return dt.toUtc();
        case String s when s.trim().isNotEmpty:
          return DateTime.tryParse(s)?.toUtc() ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
        default:
          return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      }
    }

    final DateTime published = () {
      final cand = map['publishedAt'] ??
          map['registeredDate'] ??
          map['date'] ??
          map['docDate'];
      return _parseDate(cand);
    }();

    final DateTime fetched = () {
      final cand = map['fetchedAt'] ??
          map['createdAt'] ??
          map['updatedAt'] ??
          map['ts'];
      if (cand != null) return _parseDate(cand);
      return published;
    }();

    // 제목/출처/URL 은 없어도 된다
    final title = (map['title'] ?? '').toString();
    final source = (map['source'] ?? '').toString();
    final url = (map['url'] ?? '').toString();

    // stub 모양이 rich 박스로 들어왔을 때도 살리기
    final rawPeriod = (map['periodKey'] ?? '').toString().trim();
    final String? periodKey = rawPeriod.isNotEmpty
        ? rawPeriod
        : FilingStub.makePeriodKey(published, withMonth: false);

    String? _opt(dynamic v) {
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    }

    final datasetVersion =
        _opt(map['datasetVersion']);

    final orgName =
        _opt(map['orgName'] ?? map['organization'] ?? map['org']);
    final docNo = _opt(map['docNo'] ?? map['doc_no'] ?? map['documentNo']);

    return Filing(
      id: (map['id'] ?? '').toString(),
      type: typeParsed,
      title: title,
      source: source,
      url: url,
      summary: _pickSummary(map),
      // ✅ personId / personIds / person_id 전부 본다
      personIds: _list(
        map['personIds'] ?? map['personId'] ?? map['person_id'],
      ),
      // ✅ personKeys / personKey 전부 본다
      personKeys: _list(
        map['personKeys'] ?? map['personKey'] ?? map['person_key'],
      ),
      // ✅ assetId / assetIds / asset_id 전부 본다
      assetIds: _list(
        map['assetIds'] ?? map['assetId'] ?? map['asset_id'],
      ),
      tags: _list(map['tags']),
      publishedAt: published,
      fetchedAt: fetched,
      datasetVersion: datasetVersion,
      periodKey: periodKey,
      orgName: orgName,
      docNo: docNo,
    );
  }

  String toJson() => json.encode(toMap());
  factory Filing.fromJson(String s) =>
      Filing.fromMap(json.decode(s) as Map<String, dynamic>);

  @override
  String toString() =>
      'Filing(id:$id, type:${type.name}, title:$title, periodKey:$periodKey, org:$orgName, docNo:$docNo)';

  @override
  bool operator ==(Object o) =>
      identical(this, o) ||
      (o is Filing &&
          o.id == id &&
          o.type == type &&
          o.title == title &&
          o.source == source &&
          o.url == url &&
          o.summary == summary &&
          _listEq(o.personIds, personIds) &&
          _listEq(o.personKeys, personKeys) &&
          _listEq(o.assetIds, assetIds) &&
          _listEq(o.tags, tags) &&
          o.publishedAt.millisecondsSinceEpoch ==
              publishedAt.millisecondsSinceEpoch &&
          o.fetchedAt.millisecondsSinceEpoch ==
              fetchedAt.millisecondsSinceEpoch &&
          o.datasetVersion == datasetVersion &&
          o.periodKey == periodKey &&
          o.orgName == orgName &&
          o.docNo == docNo);

  @override
  int get hashCode => Object.hash(
        id,
        type,
        title,
        source,
        url,
        summary,
        _listHash(personIds),
        _listHash(personKeys),
        _listHash(assetIds),
        _listHash(tags),
        publishedAt.millisecondsSinceEpoch,
        fetchedAt.millisecondsSinceEpoch,
        datasetVersion,
        periodKey,
        orgName,
        docNo,
      );

  // helpers
  static bool _listEq(List a, List b) {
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
