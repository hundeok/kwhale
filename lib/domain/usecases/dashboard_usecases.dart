// lib/domain/usecases/dashboard_usecases.dart
//
// 대시보드 / 통계 / 랭킹 전용 유즈케이스 묶음
//
// 목적:
// - 홈 대시보드, 부동산 탭, 차량 탭, 자산유형별 랭킹 탭이
//   리포지토리를 직접 몰라도 되게 하기 위함.
// - 이후에 캐싱(A/B), soft-filter, 실험용 덮어쓰기 넣으려면
//   프레젠테이션 말고 여기서 먼저 가로챈다.
//
// 의존:
// - lib/domain/repositories/kw_repository.dart
// - lib/core/common/kw_types.dart
//
// by dorabang 🐸

import '../repositories/kw_repository.dart';
import '../../core/common/kw_types.dart';
import '../entities/meta.dart';

/// ===============================
/// 0. 메타 / 버전 체크 유즈케이스
/// ===============================

/// 현재 로컬에 ingest 되어 있는 시드 메타 한 번에 가져오기.
///
/// - version
/// - exportedAt
/// - counts ...
///
/// 앱 첫 화면 진입 전에 "내가 지금 어떤 덤프 들고 있음?" 확인할 때 사용.
class GetSeedMetaUseCase {
  final KWRepository _repo;
  const GetSeedMetaUseCase(this._repo);

  Future<SeedMeta?> call() {
    return _repo.getSeedMeta();
  }
}

/// "이 버전 있냐?" 빠른 체크용.
///
/// 새 덤프를 받아야 하는지, 그냥 캐시로 가도 되는지 판단할 때 씀.
class HasDatasetVersionUseCase {
  final KWRepository _repo;
  const HasDatasetVersionUseCase(this._repo);

  Future<bool> call(String version) {
    return _repo.hasDatasetVersion(version);
  }
}

/// ===============================
/// 1. 대시보드 전부 한 방
/// ===============================

/// 홈/메인 대시보드 전체 스냅샷 로더.
///
/// DashboardSnapshotVM 안에는
///  - overviewCards / averagesCards
///  - assetComposition
///  - topAssetRankings
///  - realEstateAgg
///  - vehicleStats
///  - notes
/// 이 전부 들어있다.
///
/// 이 한 덩어리만 호출하면 홈 화면을 다 그릴 수 있게 설계.
class LoadDashboardSnapshotUseCase {
  final KWRepository _repo;

  const LoadDashboardSnapshotUseCase(this._repo);

  Future<DashboardSnapshotVM> call() async {
    return _repo.loadDashboardSnapshot();
  }
}

/// ===============================
/// 1-1. 대시보드 부분 슬라이서들
/// ===============================

/// "대시보드에서 파이차트만 필요해" 같은 상황용.
/// 내부적으로는 전체를 불러서 assetComposition 만 떼준다.
class LoadDashboardAssetCompositionUseCase {
  final KWRepository _repo;
  const LoadDashboardAssetCompositionUseCase(this._repo);

  Future<List<Map<String, dynamic>>> call() async {
    final dash = await _repo.loadDashboardSnapshot();
    return dash.assetComposition;
  }
}

/// "대시보드에서 자산별 TOP 카드만 필요해" 같은 상황용.
class LoadDashboardTopAssetRankingsUseCase {
  final KWRepository _repo;
  const LoadDashboardTopAssetRankingsUseCase(this._repo);

  Future<List<Map<String, dynamic>>> call() async {
    final dash = await _repo.loadDashboardSnapshot();
    return dash.topAssetRankings;
  }
}

/// ===============================
/// 2. 부동산 전용
/// ===============================

/// 부동산 지역 breakdown 테이블 전용 로더.
///
/// RealEstateStatsVM.rows =
///   [ { regionName, assetCount, personCount, totalValuation }, ... ]
///
/// "부동산 탭"이나 "지역별 상세보기" 화면은
/// 이 유즈케이스만 의존하면 된다.
class LoadRealEstateStatsUseCase {
  final KWRepository _repo;

  const LoadRealEstateStatsUseCase(this._repo);

  Future<RealEstateStatsVM> call() async {
    return _repo.loadRealEstateStats();
  }
}

/// ===============================
/// 3. 차량/이동자산 전용
/// ===============================

/// 차량 통계 전용 로더.
///
/// VehicleStatsVM 안에는:
///  - totalVehicles / totalOwners / avgVehiclesPerOwner
///  - totalVehicleValue
///  - maxHolderName / maxHolderCount / maxHolderOrgTitle
///  - avgCarValue
///  - mostExpensiveCar / cheapestCar
/// 가 포함된다.
///
/// 차량 탭(또는 대시보드 일부 카드)이 이걸 쓴다.
class LoadVehicleStatsUseCase {
  final KWRepository _repo;

  const LoadVehicleStatsUseCase(this._repo);

  Future<VehicleStatsVM> call() async {
    return _repo.loadVehicleStats();
  }
}

/// ===============================
/// 4. 자산유형별 랭킹
/// ===============================

/// 특정 자산 타입(예: "realEstate", "securities", "digitalAssets", "crypto"...)
/// 상위 랭킹 섹션 로더.
///
/// TopHoldingsSectionVM:
///   - assetType
///   - items[i] = { label, holders, totalValuation }
///
/// 홈 대시보드의 "자산별 순위"에서
/// "더보기" 눌러서 진입하는 랭킹 상세 화면이 바로 이걸 쓴다고 보면 된다.
class LoadTopHoldingsSectionUseCase {
  final KWRepository _repo;

  const LoadTopHoldingsSectionUseCase(this._repo);

  Future<TopHoldingsSectionVM> call({
    required String assetType,
    int limit = 100,
  }) async {
    return _repo.loadTopHoldingsSection(
      assetType: assetType,
      limit: limit,
    );
  }
}
