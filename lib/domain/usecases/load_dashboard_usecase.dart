// lib/domain/usecases/load_dashboard_snapshot_usecase.dart

import '../repositories/kw_repository.dart';
import '../../core/common/kw_types.dart';

/// 홈/대시보드 화면 전체에 필요한 스냅샷을 불러오는 유즈케이스.
///
/// 이 유즈케이스는 Presentation(ViewModel/UI)이
///   - statsBox 구조
///   - 로컬 Hive 스키마
///   - 인덱스 규약
/// 이런 내부 디테일 전혀 몰라도 되게 한다.
///
/// 반환값 DashboardSnapshotVM 안에는:
///   - overviewCards / averagesCards (상단 카드 숫자들)
///   - assetComposition (자산 비중 파이차트 + 상세 리스트)
///   - topAssetRankings (자산별 최상위 보유자 카드들)
///   - realEstateAgg (지역별 부동산 breakdown 테이블 데이터)
///   - vehicleStats (차량 통계 블럭)
///   - notes (하단 주석/면책)
///
/// 필요 시 여기서 캐싱, 정렬, 포맷(normalization) 등을 추가할 수 있다.
/// 현재는 repo 그대로 pass-through 하되, 최소 방어만 한다.
class LoadDashboardSnapshotUseCase {
  final KWRepository _repo;

  const LoadDashboardSnapshotUseCase(this._repo);

  Future<DashboardSnapshotVM> call() async {
    final snap = await _repo.loadDashboardSnapshot();

    // 후처리/방어 예시:
    // - null 리스트를 빈 리스트로 강제 (repo가 이미 보장하지만 double-safety)
    // - topAssetRankings 정렬 규칙 고정 (amount 내림차순)
    // - realEstateAgg 정렬 규칙 고정 (totalValuation 내림차순)
    //
    // 이렇게 하면 UI는 "정렬은 항상 여기 UseCase가 해준다"고 믿고 그냥 바인딩 가능.

    final sortedTopAssetRankings = List<Map<String, dynamic>>.from(
      snap.topAssetRankings,
    )..sort((a, b) {
        final av = _asInt(a['amount']);
        final bv = _asInt(b['amount']);
        return bv.compareTo(av); // desc
      });

    final sortedRealEstateAgg = List<Map<String, dynamic>>.from(
      snap.realEstateAgg,
    )..sort((a, b) {
        final av = _asInt(a['totalValuation']);
        final bv = _asInt(b['totalValuation']);
        return bv.compareTo(av); // desc
      });

    return DashboardSnapshotVM(
      exportDate: snap.exportDate,
      totalPersons: snap.totalPersons,
      overviewCards: snap.overviewCards,
      averagesCards: snap.averagesCards,
      assetComposition: snap.assetComposition,
      topAssetRankings: sortedTopAssetRankings,
      realEstateAgg: sortedRealEstateAgg,
      vehicleStats: snap.vehicleStats,
      notes: snap.notes,
    );
  }

  // 작은 헬퍼: dynamic → int
  int _asInt(dynamic v) {
    if (v is num) return v.toInt();
    return int.tryParse('${v ?? ''}') ?? 0;
  }
}
