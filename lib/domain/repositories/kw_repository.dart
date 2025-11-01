// lib/domain/repositories/kw_repository.dart

import '../../core/common/kw_types.dart';
import '../entities/asset.dart';
import '../entities/person.dart';
import '../entities/filing.dart';
import '../entities/meta.dart';
import '../entities/equity_holding.dart';

/// KWRepository (도메인 중심 리포지토리)
///
/// 역할 두 가지:
/// 1) 프레젠테이션이 바로 바인딩할 수 있는 VM 제공 (기존 코드 호환)
/// 2) 도메인 엔티티(Person/Asset/Holding/FilingStub/Filing/SeedMeta) 직접 접근
///
/// ingest 파이프라인이 바뀌어도 앱 단은 이 인터페이스만 보면 된다.
abstract class KWRepository {
  // ---------------------------------------------------------------------------
  // 0. 메타/상태
  // ---------------------------------------------------------------------------

  /// 현재 로컬에 ingest 되어 있는 시드 데이터의 메타정보
  /// (버전/해시/카운트/부트스트랩 시각)
  Future<SeedMeta?> getSeedMeta();

  /// 현재 로컬이 특정 버전을 가지고 있는지 빠르게 체크할 때 사용
  Future<bool> hasDatasetVersion(String version);

  // ---------------------------------------------------------------------------
  // 1. 대시보드 / 통계 (기존 VM 유지)
  // ---------------------------------------------------------------------------

  /// 홈 대시보드 풀 스냅샷.
  ///
  /// - 상단 요약 카드(overviewCards, averagesCards)
  /// - 자산 구성 파이차트(assetComposition)
  /// - 자산별 상위보유자 랭킹(topAssetRankings)
  /// - 지역별 부동산 breakdown(realEstateAgg)
  /// - 차량 통계(vehicleStats)
  /// - 주석/면책(notes)
  Future<DashboardSnapshotVM> loadDashboardSnapshot();

  /// 부동산 지역 breakdown 전용
  Future<RealEstateStatsVM> loadRealEstateStats();

  /// 차량/이동자산 통계 전용
  Future<VehicleStatsVM> loadVehicleStats();

  /// 특정 자산 타입(예: "stock","building","land","digitalAsset"…) 상위 랭킹
  Future<TopHoldingsSectionVM> loadTopHoldingsSection({
    required String assetType,
    int limit = 100,
  });

  // ---------------------------------------------------------------------------
  // 2. 지도 / 공간 질의
  // ---------------------------------------------------------------------------

  /// 지도 클러스터 핀 질의.
  ///
  /// - bbox, zoom으로 GeoPin[]
  /// - typeName이 주어지면 asset.type == typeName 인 것만 포함
  Future<List<GeoPin>> queryMapByBBox(
    BBox bbox, {
    int zoom = 12,
    String? typeName,
  });

  // ---------------------------------------------------------------------------
  // 3. 검색
  // ---------------------------------------------------------------------------

  /// 전역 검색.
  /// 인물 / 자산 / 보유 종목(holding)에서 부분일치.
  /// 섹션별 최대 limitPerSection개씩.
  Future<SearchResult> search(
    String q, {
    int limitPerSection = 30,
  });

  // ---------------------------------------------------------------------------
  // 4. 엔티티 단일/컬렉션 접근
  // ---------------------------------------------------------------------------

  /// 🆕 전체 자산 풀스캔 (리스트 페이지 / 캐시 구축용)
  ///
  /// - ingest 때 Hive/Isar에 모두 들어가 있다는 전제
  /// - 정렬/필터는 상위(usecase/UI)에서 처리
  /// - 대량일 수 있으니 구현체에서는 lazy / chunk 로딩 고려
  Future<List<Asset>> getAllAssets();

  /// 🆕 전체 신고서 풀스캔 (리스트 페이지 / 디버그용)
  ///
  /// - FilingStub → FilingVM 변환까지 해서 바로 쓸 수 있게
  /// - 사람이 많은 프로젝트니까 limit 필요하면 나중에 시그니처 확장
  Future<List<FilingVM>> getAllFilings();

  /// 사람 단일 조회
  Future<Person?> getPersonById(String personId);

  /// 사람 요약 스냅샷 (이번판 추가)
  ///
  /// - person 본체
  /// - 최근 신고 시점
  /// - 자산 개수
  /// - 지역 힌트
  /// 등을 한 번에.
  Future<PersonSnapshotVM?> loadPersonSnapshot(String personId);

  /// 간단한 필터 기반 사람 목록 (org/title/role 일부일치)
  Future<List<Person>> listPersons({
    String? org,
    String? title,
    String? role,
    int limit = 200,
  });

  /// 자산 단일 레코드 (미니멈).
  /// valuation/detail/address/좌표 등 Asset 엔티티 그대로.
  Future<Asset?> getAssetById(String assetId);

  /// 특정 신고서(filingId)에 속한 모든 자산
  Future<List<Asset>> listAssetsByFiling(String filingId);

  /// 특정 사람(personId)이 가진(신고한) 모든 자산 (기존 시그니처)
  Future<List<Asset>> listAssetsByPerson(String personId);

  /// ✅ 유즈케이스 전용 alias (현 구조와 동일 데이터)
  /// 구현에서는 listAssetsByPerson(...)을 그대로 호출해도 된다.
  Future<List<Asset>> getAssetsByPerson(String personId);

  /// 홀딩(증권·세부내역) 단일
  Future<Holding?> getHoldingById(String holdingId);

  /// 하나의 자산에 매달려 있는 모든 holding (주식/채권/펀드 등)
  Future<List<Holding>> listHoldingsByAsset(String assetId);

  /// 신고서 메타(FilingStub) → 로컬 Hive filings 박스랑 1:1
  Future<FilingStub?> getFilingStub(String filingId);

  /// 사람 기준으로 해당 사람이 낸 신고서들 (기존 시그니처)
  Future<List<FilingStub>> listFilingsByPerson(String personId);

  /// ✅ 유즈케이스 전용 VM 버전
  /// (UI에서 바로 쓸 수 있는 FilingVM 리스트)
  Future<List<FilingVM>> getFilingsByPerson(String personId);

  /// 뉴스/공시/리포트 등 리치 문서
  Future<Filing?> getFiling(String filingId);

  /// 여러 조건으로 신고서 목록 가져오기
  Future<List<Filing>> listFilings({
    String? personId,
    String? assetId,
    FilingType? type,
    int limit = 100,
  });

  // ---------------------------------------------------------------------------
  // 5. 자산 상세 뷰모델
  // ---------------------------------------------------------------------------

  /// 자산 상세 확장형.
  ///
  /// - asset 본체
  /// - holdings
  /// - ownerPersons
  /// - filingMeta
  Future<AssetDetailVM?> loadAssetDetail(String assetId);
}
