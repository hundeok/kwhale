// lib/domain/usecases/filing_usecase.dart
//
// 신고서(Filing) 관련 유즈케이스 모음
//
// - LoadAllFilingsUseCase        : 로컬에 있는 모든 신고서(FilingVM) 한 번에
// - LoadFilingsByPersonUseCase   : 사람 기준으로 신고서 타임라인
// - LoadFilingDetailUseCase      : 신고서 단건 상세
// - ListFilingsUseCase           : personId / assetId / type 조건부 조회
//
// 레포지토리: KWRepository 에 이미 대응 메서드 있음.
//   - getAllFilings()
//   - getFilingsByPerson(personId)
//   - getFiling(filingId)
//   - listFilings(...)

import '../../core/common/kw_types.dart';
import '../entities/filing.dart';
import '../repositories/kw_repository.dart';

/// 전체 신고서 가져오기
///
/// 로컬 Hive/Isar 에 들어있는 모든 신고서를 한 번에 받아온다.
/// UI 에서는 kwAllFilingsProvider → 이 유즈케이스 호출해서 바로 리스트 바인딩하면 됨.
class LoadAllFilingsUseCase {
  final KWRepository _repo;
  const LoadAllFilingsUseCase(this._repo);

  /// FilingVM 리스트로 내려옴 (리스트 화면 바로 바인딩 가능)
  Future<List<FilingVM>> call() {
    return _repo.getAllFilings();
  }
}

/// 사람 기준 신고서 타임라인
///
/// PersonDetail / PersonQuickSheet 에서 "이 사람이 지금까지 낸 신고서" 보여줄 때 사용.
class LoadFilingsByPersonUseCase {
  final KWRepository _repo;
  const LoadFilingsByPersonUseCase(this._repo);

  Future<List<FilingVM>> call(String personId) async {
    if (personId.isEmpty) return const <FilingVM>[];
    return _repo.getFilingsByPerson(personId);
  }
}

/// 신고서 단건 상세
///
/// 타임라인 → 신고서 눌렀을 때 열리는 상세 시트/페이지에서 사용.
class LoadFilingDetailUseCase {
  final KWRepository _repo;
  const LoadFilingDetailUseCase(this._repo);

  Future<Filing?> call(String filingId) async {
    if (filingId.isEmpty) return null;
    return _repo.getFiling(filingId);
  }
}

/// 조건부 신고서 목록
///
/// - personId 로 필터
/// - assetId 로 필터
/// - FilingType 으로 필터
/// 셋 다 안 넣으면 최신부터 limit 개수만큼 던지는 식으로 구현체가 처리.
class ListFilingsUseCase {
  final KWRepository _repo;
  const ListFilingsUseCase(this._repo);

  Future<List<Filing>> call({
    String? personId,
    String? assetId,
    FilingType? type,
    int limit = 100,
  }) {
    return _repo.listFilings(
      personId: personId,
      assetId: assetId,
      type: type,
      limit: limit,
    );
  }
}
