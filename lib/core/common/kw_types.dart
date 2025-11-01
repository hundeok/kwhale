// lib/core/common/kw_types.dart
//
// 공용 타입/뷰모델 모음.
//
// 포함:
// - 지도/타일 좌표 유틸(BBox, tileFromLatLng, tileCenter, GeoPin)
// - 상위 보유 종목 집계(TopHolding)
// - 검색 관련(SearchHit / SearchResult)
// - 대시보드/스냅샷/차량/부동산/랭킹 뷰모델들
// - 자산 상세 뷰모델(AssetDetailVM) ← assetKind / includeInTotal 추가
// - 사람 스냅샷 뷰모델(PersonSnapshotVM)
// - 신고서 VM(FilingVM)
//
// 전부 불변 DTO 컨셉:
//  - 모든 필드는 final
//  - 생성자는 const
//
// 주의:
//  - math.pow()는 num 리턴이라 double로 캐스팅.
//  - BBox.contains()는 min/max가 뒤집혀 들어와도 안전하게 비교.
//  - VehicleStatsVM 등은 repo가 fallback(0/[])를 채워서라도 항상 유효하게
//    만들어서 넘겨주는 걸 전제로 required 로 잡는다.

import 'dart:math' as math;

import '../../domain/entities/asset.dart';
import '../../domain/entities/filing.dart';

/// ─────────────────────────────────────────────
/// 0) 표준 자산 축 (ingest에서 박아둔 문자열 그대로 씀)
/// ─────────────────────────────────────────────
///
/// 원본에서 들어오는 "예금/증권/가상자산/채무/토지/건물/기타" 같은 걸
/// ingest 에서 아래 문자열로 통일해준다.
/// UI/리포/검색은 이 문자열만 보면 됨.
class KAssetKinds {
  KAssetKinds._();

  static const String deposit = 'deposit';
  static const String security = 'security';
  static const String digitalAsset = 'digital_asset';
  static const String liability = 'liability';
  static const String realEstateLand = 'real_estate_land';
  static const String realEstateBuilding = 'real_estate_building';
  static const String other = 'other';

  /// 널이거나 모르는 값이면 other
  static String normalize(String? raw) {
    final v = (raw ?? '').trim();
    switch (v) {
      case deposit:
      case security:
      case digitalAsset:
      case liability:
      case realEstateLand:
      case realEstateBuilding:
      case other:
        return v;
      default:
        return other;
    }
  }

  /// “채무 빼고 합계” 같은 기본 정책에서 쓸 때
  static bool isCountable(String? kind) {
    kind = normalize(kind);
    return kind != liability;
  }
}

/// 지도 뷰포트 경계 박스 (minLat/minLng/maxLat/maxLng)
class BBox {
  final double minLat;
  final double minLng;
  final double maxLat;
  final double maxLng;

  const BBox(this.minLat, this.minLng, this.maxLat, this.maxLng);

  /// 위도/경도(lat,lng)가 이 BBox 안에 포함되는지 여부.
  ///
  /// 추가 안전장치:
  ///   minLat > maxLat 처럼 잘못된 순서가 와도 내부에서 swap해서 판정.
  bool contains(double lat, double lng) {
    final loLat = (minLat < maxLat) ? minLat : maxLat;
    final hiLat = (minLat < maxLat) ? maxLat : minLat;
    final loLng = (minLng < maxLng) ? minLng : maxLng;
    final hiLng = (minLng < maxLng) ? maxLng : minLng;

    return lat >= loLat && lat <= hiLat && lng >= loLng && lng <= hiLng;
  }

  @override
  String toString() =>
      'BBox(lat:$minLat..$maxLat, lng:$minLng..$maxLng)';
}

/// 지도 핀/클러스터용 집계 결과
class GeoPin {
  final double lat;
  final double lng;
  final int count; // 이 위치(클러스터)에 있는 자산 개수
  final int totalValuation; // 해당 자산들의 신고서 기준 평가액 합계(KRW)

  const GeoPin({
    required this.lat,
    required this.lng,
    required this.count,
    required this.totalValuation,
  });

  @override
  String toString() =>
      'GeoPin(lat:$lat,lng:$lng,count:$count,totalValuation:$totalValuation)';
}

/// 상위 보유 항목(자산 타입별 랭킹 뽑을 때 사용)
class TopHolding {
  final String name; // 종목/라벨 (e.g. '삼성전자', '서울 강남 아파트', 'BTC')
  final int holders; // 보유 "명 수" 근사
  final int totalValuation; // 해당 항목 평가액 합산(KRW)

  const TopHolding({
    required this.name,
    required this.holders,
    required this.totalValuation,
  });

  @override
  String toString() =>
      'TopHolding(name:$name,holders:$holders,totalValuation:$totalValuation)';
}

/// 🔁 레거시/라이트 버전 대시보드 VM
///
/// statsBox('latest')에서 exportDate / totalPersons / overview / averages /
/// assetComposition[] / highestHolders{} 만 간단히 뽑아 쓰던 구 버전.
/// 여전히 일부 화면에서 쓰고 있을 수 있으므로 유지.
///
/// 👉 이번판부터 assetComposition 원소에는
///    'type' 이나 'kind' 둘 중 하나가 들어올 수 있다.
///    UI 에서는 우선순위: kind → type 으로 쓰면 된다.
class DashboardVM {
  final DateTime? exportDate;
  final int totalPersons;

  /// ex) { 'netWorthTotal': ..., 'debtTotal': ... }
  final Map<String, num> overview;

  /// ex) { 'avgRealEstatePerPerson': ... }
  final Map<String, num> averages;

  /// 자산 구성 파이차트용
  /// [
  ///   { 'type': '부동산', or 'kind': 'real_estate_building', 'totalValuation': ..., 'count': ..., 'percentage': ... },
  ///   ...
  /// ]
  final List<Map<String, dynamic>> assetComposition;

  /// { 'netWorth': {...}, 'securities': {...}, ... }
  /// 이건 그냥 raw map 그대로 박는다.
  final Map<String, dynamic> highestHolders;

  const DashboardVM({
    required this.exportDate,
    required this.totalPersons,
    required this.overview,
    required this.averages,
    required this.assetComposition,
    required this.highestHolders,
  });

  @override
  String toString() =>
      'DashboardVM(totalPersons:$totalPersons,exportDate:$exportDate)';
}

/// 검색 결과의 1줄 요약
class SearchHit {
  final String kind; // 'person' | 'asset' | 'holding'
  final String id; // entity id
  final String title;
  final String subtitle;

  const SearchHit({
    required this.kind,
    required this.id,
    required this.title,
    required this.subtitle,
  });

  /// ✅ overview_page.dart 등 UI 단에서
  ///  kind 에 따라 바로 분기해서 쓰도록 해주는 호환용 게터
  ///
  /// - asset 검색이면 → id 그대로
  /// - 아니면 → 빈 문자열
  String get assetId => kind == 'asset' ? id : '';

  /// ✅ person / holding 검색일 때 바로 personId 로 접근 가능하게
  ///
  /// - person → id
  /// - holding → 보통 holder 기준이므로 일단 id 넘겨줌
  /// - 그 외 → 빈 문자열
  String get personId => (kind == 'person' || kind == 'holding') ? id : '';

  @override
  String toString() =>
      'SearchHit(kind:$kind,id:$id,title:$title,subtitle:$subtitle)';
}

/// 전역 검색 결과
class SearchResult {
  final List<SearchHit> persons;
  final List<SearchHit> assets;
  final List<SearchHit> holdings;

  const SearchResult({
    required this.persons,
    required this.assets,
    required this.holdings,
  });

  @override
  String toString() =>
      'SearchResult(persons:${persons.length},assets:${assets.length},holdings:${holdings.length})';
}

// ─────────────────────────────────────────────
// WebMercator tile helpers (지도 클러스터링용)
// ─────────────────────────────────────────────

/// 위/경도(lat,lng) → WebMercator 타일 좌표(z/x/y)
///
/// zoom은 일반적으로 10~16 사이.
/// 여기선 기본 12 (data/constants/index_keys.dart 의 tileZoomDefault 와
/// 런타임에서만 맞춰 쓰면 됨; core/common 은 data 에 의존 안 함).
({int z, int x, int y}) tileFromLatLng(
  double lat,
  double lng, {
  int zoom = 12,
}) {
  // math.pow() → num이라서 double 캐스팅
  final double n = math.pow(2.0, zoom).toDouble();

  final double xFloat = (lng + 180.0) / 360.0 * n;
  final int x = xFloat.floor();

  final double latRad = lat * math.pi / 180.0;
  final double yFloat =
      (1.0 -
              math.log(math.tan(latRad) + 1 / math.cos(latRad)) / math.pi) /
          2.0 *
          n;
  final int y = yFloat.floor();

  return (z: zoom, x: x, y: y);
}

/// 타일(z/x/y)의 대표 좌표(lat,lng)를 근사.
({double lat, double lng}) tileCenter(int z, int x, int y) {
  final double n = math.pow(2.0, z).toDouble();

  final double tileLng = x / n * 360.0 - 180.0;

  final double y2 = math.pi * (1 - 2 * y / n);
  final double tileLat = 180.0 /
      math.pi *
      math.atan(
        0.5 * (math.exp(y2) - math.exp(-y2)),
      );

  return (lat: tileLat, lng: tileLng);
}

// ─────────────────────────────────────────────
// ==== 새 대시보드 / 상세 화면용 뷰모델 DTO들 ====
// ─────────────────────────────────────────────

/// 홈 전체 스냅샷(강화형)
///
/// DashboardSnapshotVM는 홈/메인 대시보드에서
/// 한 번에 다 써버릴 수 있게 statsBox('latest') + 파생치까지
/// 전부 모은 형태.
///
/// 👉 이번판부터 assetComposition 원소는 'kind' 우선이다.
///    레거시 데이터가 'type' 으로만 와도 UI 는 계속 살아야 하니까
///    렌더러에서 (e['kind'] ?? e['type']) 로 쓰면 된다.
class DashboardSnapshotVM {
  const DashboardSnapshotVM({
    required this.exportDate,
    required this.totalPersons,
    required this.overviewCards,
    required this.averagesCards,
    required this.assetComposition,
    required this.topAssetRankings,
    required this.realEstateAgg,
    required this.vehicleStats,
    required this.notes,
  });

  /// 통계 산출 기준 시각
  final DateTime? exportDate;

  /// 전체 공개대상 인물 수 등
  final int totalPersons;

  /// 상단 요약 카드들
  /// ex) { 'netWorthTotal': ..., 'debtTotal': ..., 'netWorthAvg': ... }
  final Map<String, dynamic> overviewCards;

  /// 1인 평균 등 세부 카드들
  final Map<String, dynamic> averagesCards;

  /// 자산 구성 파이차트/리스트용
  /// [
  ///   { 'kind': 'deposit', 'totalValuation': 9.3e12, 'count': 2152, 'percentage': 61.2, 'includeInTotal': true },
  ///   ...
  /// ]
  /// includeInTotal 이 있으면 그걸로 필터하고,
  /// 없으면 kind == liability 만 빼는 식으로 렌더러에서 처리하면 된다.
  final List<Map<String, dynamic>> assetComposition;

  /// "자산별 순위" 카드 모음.
  /// [
  ///   {
  ///     'assetType': '부동산',
  ///     'topHolderName': 'OOO',
  ///     'amount': 5081000000000,
  ///     'extra': '법원행정처 · 기획조정실장',
  ///   },
  ///   ...
  /// ]
  final List<Map<String, dynamic>> topAssetRankings;

  /// 지역별 부동산 breakdown
  final List<Map<String, dynamic>> realEstateAgg;

  /// 차량 통계 카드 전체 블럭
  final VehicleStatsVM vehicleStats;

  /// 하단 주석/면책 조항 등
  final List<String> notes;

  @override
  String toString() =>
      'DashboardSnapshotVM(totalPersons:$totalPersons,exportDate:$exportDate)';
}

/// 부동산 지역 breakdown 테이블 전용
class RealEstateStatsVM {
  const RealEstateStatsVM({
    required this.rows,
  });

  /// rows[i] = {
  ///   'regionName': '서울특별시',
  ///   'assetCount': 6594,
  ///   'personCount': 2886,
  ///   'totalValuation': 39700000000000,
  /// }
  final List<Map<String, dynamic>> rows;

  @override
  String toString() => 'RealEstateStatsVM(rows:${rows.length})';
}

/// 차량 통계 전용 카드 뷰모델
class VehicleStatsVM {
  const VehicleStatsVM({
    required this.totalVehicles, // 전체 차량 대수
    required this.totalOwners, // 차량 보유자 수
    required this.avgVehiclesPerOwner, // 1인당 평균 차량 수
    required this.totalVehicleValue, // 전체 차량 신고가치 총합(KRW)
    required this.maxHolderName, // 차량 가장 많이 가진 사람 이름
    required this.maxHolderCount, // 그 사람이 가진 차량 대수
    required this.maxHolderOrgTitle, // 그 사람 직함/소속
    required this.avgCarValue, // 차량 1대 평균가치(KRW)
    required this.mostExpensiveCar, // { ownerName, valueKRW, desc }
    required this.cheapestCar, // { ownerName, valueKRW, desc }
  });

  final int totalVehicles;
  final int totalOwners;
  final double avgVehiclesPerOwner;
  final int totalVehicleValue;

  final String maxHolderName;
  final int maxHolderCount;
  final String maxHolderOrgTitle;

  final int avgCarValue;

  final Map<String, dynamic> mostExpensiveCar;
  final Map<String, dynamic> cheapestCar;

  @override
  String toString() =>
      'VehicleStatsVM(totalVehicles:$totalVehicles,totalOwners:$totalOwners)';
}

/// 특정 자산 타입 상위 랭킹 섹션 (예: "stock", "building", "crypto"...)
class TopHoldingsSectionVM {
  const TopHoldingsSectionVM({
    required this.assetType,
    required this.items,
  });

  final String assetType;

  /// items[i] = {
  ///   'label': '삼성전자',
  ///   'holders': 123,
  ///   'totalValuation': 999999999,
  /// }
  final List<Map<String, dynamic>> items;

  @override
  String toString() =>
      'TopHoldingsSectionVM(assetType:$assetType,items:${items.length})';
}

/// 자산 상세 뷰모델(확장형)
///
/// Asset (기본 필드 + personId / declaredPeriod / locationId / category 등)
/// + holdings (해당 asset 관련 보유 정보들)
/// + ownerPersons (소유자/관련자 요약)
/// + filingMeta (최신 신고서 스냅샷)
///
/// ❗️주의: 이건 어디까지나 "UI가 쓰기 좋은 형태"다.
/// data/models 쪽에서 바로 이걸 쓰지 말고, repo에서 변환해서 넘겨라.
///
/// ❗️2025-10 ingest 확장:
/// - assetKind: ingest 가 표준화해서 내려준 축
/// - includeInTotal: 합계/파이에서 기본적으로 포함할지 여부
class AssetDetailVM {
  const AssetDetailVM({
    required this.asset,
    required this.holdings,
    required this.ownerPersons,
    required this.filingMeta,
    this.assetKind,
    this.includeInTotal = true,
  });

  final Asset asset;

  /// holdings[i] = {
  ///   'holderName': '홍길동',
  ///   'shares': 1234,
  ///   'pct': 12.3,
  ///   'valueKRW': 456000000,
  /// }
  final List<Map<String, dynamic>> holdings;

  /// ownerPersons[i] = {
  ///   'id': 'kw_person_abc',
  ///   'name': '홍길동',
  ///   'org': '국회',
  ///   'title': '의원',
  /// }
  final List<Map<String, dynamic>> ownerPersons;

  /// filingMeta = {
  ///   'filingId': 'kw_filing_2024_xxx',
  ///   'registeredDate': '2024-03-28T00:00:00Z',
  ///   'personId': 'kw_person_abc',
  /// }
  final Map<String, dynamic>? filingMeta;

  /// ingest 에서 표준화한 자산 축
  /// ex) deposit / security / digital_asset / liability / ...
  final String? assetKind;

  /// “채무 빼고 합계” 같은 데서 쓸 깃발
  /// 없음(null) → true 로 봄
  final bool includeInTotal;

  @override
  String toString() => 'AssetDetailVM('
      'asset:${asset.id},'
      'kind:$assetKind,'
      'includeInTotal:$includeInTotal,'
      'holdings:${holdings.length},'
      'owners:${ownerPersons.length}'
      ')';
}

// ─────────────────────────────────────────────
// ==== 이번판 추가 DTO들 ====
// ─────────────────────────────────────────────

/// 사람 스냅샷 VM
///
/// - 인물 상세 페이지 첫 화면 / 우측 패널에서 바로 쓰는 용도
/// - 실제 Person 엔티티에서 들어올 수 있는 부가 필드(regionHint, latestDeclaredPeriod, assetCount)를
///   한 번에 묶어둔 형태
/// - filings 는 간단 버전(최근 신고 몇 개만)으로 붙일 수 있게 해둔다.
///
/// ❗️ ingest 쪽에서 personKey 를 name|org|title 해시로 만들었으면
///    여기 넘어오는 personId 에는 그 personKey 를 그냥 넣으면 된다.
///    (UI 입장에서는 “id = key”면 끝)
class PersonSnapshotVM {
  const PersonSnapshotVM({
    required this.personId,
    required this.name,
    required this.org,
    required this.title,
    required this.regionHint,
    required this.latestDeclaredPeriod,
    required this.assetCount,
    required this.filings,
  });

  final String personId;
  final String name;
  final String? org;
  final String? title;

  /// ex) "서울특별시 강남구"
  final String? regionHint;

  /// ex) "2025-01", "2024-12"
  final String? latestDeclaredPeriod;

  /// 이 인물이 가진 자산 수 (ingest 때 누적)
  final int? assetCount;

  /// 최근 신고서들 (간단 VM)
  final List<FilingVM> filings;

  @override
  String toString() =>
      'PersonSnapshotVM(id:$personId,name:$name,assets:$assetCount,filings:${filings.length})';
}

/// 신고서 VM (UI 친화형)
///
/// - rich 필드가 있으면 title/source/url 에 넣어두고
/// - 최소형 덤프라도 id/personId/registeredDate 는 항상 채워둔다.
class FilingVM {
  const FilingVM({
    required this.id,
    required this.personId,
    required this.registeredDate,
    this.title,
    this.source,
    this.url,
    this.type,

    // ↓↓↓ 아래는 UI 시트에서만 쓰는 선택 필드들 (있을 때만 채움)
    this.formName,
    this.year,
    this.reportYear,
    this.submittedAt,
    this.createdAt,
    this.status,
    this.filerName,
    this.personName,
    this.filerPosition,
    this.personPosition,
    this.organization,
    this.department,
    this.totalAssets,
    this.estateTotal,
    this.assetTotal,
    this.totalLiabilities,
    this.liabilityTotal,
    this.notes,
    this.memo,
    this.remark,
    this.period,
    this.formCode,
    this.attachments,
    this.sourceUrl,
    this.originalUrl,
  });

  /// 신고서/문서 ID
  final String id;

  /// 이 신고서/문서에 "연관된" 사람 ID
  /// - stub 에서는 항상 1명이라 문자열로 바로 들어오고
  /// - rich 에서는 여러 명 중 첫 번째(대표)만 넣는다.
  final String personId;

  /// 신고/게재/발행 시각
  /// - stub → registeredDate
  /// - rich → publishedAt
  final DateTime? registeredDate;

  /// 문서 제목 (있으면)
  final String? title;

  /// 출처/언론사/기관명 (있으면)
  final String? source;

  /// 원문 URL (있으면)
  final String? url;

  /// FilingType 문자열 (ex. "filing", "news", "report", ...)
  final String? type;

  // ─────────────────────────────────────────────
  // ★ UI 전용 확장 필드들 ★
  // ─────────────────────────────────────────────

  /// 표시용 서식 이름 (예: "재산변동사항 신고서")
  final String? formName;

  /// 신고 연도
  final int? year;

  /// 별도 보고 연도 필드가 있을 때
  final int? reportYear;

  /// 제출일(문자열) – ISO든 yyyy-MM-dd든 들어온 그대로 써버림
  final String? submittedAt;

  /// 생성일(문자열)
  final String? createdAt;

  /// 상태 (submitted/draft/rejected …)
  final String? status;

  /// 신고자 이름
  final String? filerName;

  /// 연결된 인물 이름 (filerName 없을 때 fallback)
  final String? personName;

  /// 신고자 직책
  final String? filerPosition;

  /// 연결된 인물 직책
  final String? personPosition;

  /// 기관명
  final String? organization;

  /// 부서명
  final String? department;

  /// 총자산
  final num? totalAssets;

  /// 부동산 총액
  final num? estateTotal;

  /// 기타 자산 총액
  final num? assetTotal;

  /// 총부채
  final num? totalLiabilities;

  /// 기타 부채 총액
  final num? liabilityTotal;

  /// 비고
  final String? notes;

  /// 메모
  final String? memo;

  /// remark
  final String? remark;

  /// 신고 기간/키 (예: "2025", "2025-03")
  final String? period;

  /// 서식 코드
  final String? formCode;

  /// 첨부 파일들
  final List<String>? attachments;

  /// 원본/포털 URL
  final String? sourceUrl;

  /// 오리지널 URL
  final String? originalUrl;

  /// ✅ 리치 Filing → VM 변환
  ///
  /// Filing(리치)은 구조가 다르다:
  /// - personId 필드 없음 → personIds(List<String>) 중 첫 번째 것만 사용
  /// - registeredDate 없음 → publishedAt 사용
  /// - type 은 enum 이라 name 사용
  factory FilingVM.fromFiling(Filing f) {
    final String pid = (f.personIds.isNotEmpty) ? f.personIds.first : '';
    final int y = f.publishedAt.toUtc().year;

    return FilingVM(
      id: f.id,
      personId: pid,
      registeredDate: f.publishedAt,
      title: f.title.isNotEmpty ? f.title : null,
      source: f.source.isNotEmpty ? f.source : null,
      url: f.url.isNotEmpty ? f.url : null,
      type: f.type.name,
      year: y,
      reportYear: y,
      submittedAt: f.publishedAt.toUtc().toIso8601String(),
      createdAt: f.fetchedAt.toUtc().toIso8601String(),
      status: 'published',
      period: f.periodKey,
      sourceUrl: f.url.isNotEmpty ? f.url : null,
      originalUrl: f.url.isNotEmpty ? f.url : null,
      notes: f.summary,
      attachments: const <String>[],
    );
  }

  /// ✅ Stub → VM 변환
  ///
  /// Hive filings 박스에 들어있는 얇은 행(FilingStub)에서
  /// UI가 바로 쓸 수 있게 바꿔주는 버전.
  factory FilingVM.fromStub(FilingStub s) {
    final dt = s.registeredDate.toUtc();
    final y = dt.year;

    return FilingVM(
      id: s.id,
      personId: s.personId,
      registeredDate: dt,
      title: '공직자 재산신고서',
      source: null,
      url: null,
      type: FilingType.filing.name,
      formName: '재산 신고서',
      year: y,
      reportYear: y,
      submittedAt: dt.toIso8601String(),
      createdAt: dt.toIso8601String(),
      status: 'submitted',
      period: s.periodKey,
      attachments: const <String>[],
    );
  }

  @override
  String toString() =>
      'FilingVM(id:$id,person:$personId,date:$registeredDate,title:$title,year:$year,status:$status)';
}
