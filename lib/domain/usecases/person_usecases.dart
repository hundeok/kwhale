// lib/domain/usecases/person_usecases.dart

import '../repositories/kw_repository.dart';
import '../../core/common/kw_types.dart'; // PersonSnapshotVM, FilingVM 등
import '../entities/asset.dart';

/// 사람 요약(프로필) 로더
class LoadPersonSnapshotUseCase {
  final KWRepository _repo;
  const LoadPersonSnapshotUseCase(this._repo);

  Future<PersonSnapshotVM?> call(String personId) {
    return _repo.loadPersonSnapshot(personId);
  }
}

/// 사람 → 자산 리스트
class GetPersonAssetsUseCase {
  final KWRepository _repo;
  const GetPersonAssetsUseCase(this._repo);

  Future<List<Asset>> call(String personId) {
    // repo 쪽에서 listAssetsByPerson / getAssetsByPerson 둘 중 하나 구현돼 있음
    return _repo.getAssetsByPerson(personId);
  }
}

/// 사람 → 신고서(VM) 리스트
class GetPersonFilingsUseCase {
  final KWRepository _repo;
  const GetPersonFilingsUseCase(this._repo);

  Future<List<FilingVM>> call(String personId) {
    return _repo.getFilingsByPerson(personId);
  }
}
