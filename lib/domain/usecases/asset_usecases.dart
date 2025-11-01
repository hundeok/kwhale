// lib/domain/usecases/asset_usecases.dart

import '../repositories/kw_repository.dart';
import '../../domain/entities/asset.dart';
import '../../core/common/kw_types.dart';

/// ======================================================
/// 자산 / 인물 연계 유즈케이스 최종형
/// ======================================================
///
/// 이 파일 하나만 import 해서 아래 전부 쓸 수 있게 설계:
/// - GetAllAssetsUseCase            : 전체 자산 목록(리스트/검색 초기 데이터용)
/// - GetAssetUseCase                : 자산 라이트 조회
/// - LoadAssetDetailUseCase         : 자산 상세(holding, owner, filing 메타 포함)
/// - LoadAssetsByPersonUseCase      : 사람 기준 → 이 사람이 가진/신고한 자산들
/// - LoadFilingsByPersonUseCase     : 사람 기준 → 신고 타임라인
/// - LoadPersonSnapshotUseCase      : 사람 1명 요약(people header 용)
///
/// 레포지토리 단에서 이미 인덱스가 준비돼 있어야 한다:
///  - asset_by_person:<personId>
///  - filing_by_person:<personId>
///  - persons box 에 personId → Map 저장됨
///
/// 지금 코어/데이터에 깔아둔 인덱스를 “위에서” 쓰려는 목적이니까
/// 이 구조가 맞다.

/// ------------------------------------------------------
/// 0) 전체 자산 목록
/// ------------------------------------------------------
///
/// 리스트 페이지(AssetListPage)에서 전역으로 한 방에 읽어올 때 사용.
/// 레포지토리에서 Hive 풀스캔 or 인덱스 조회하도록 만들어둔 걸
/// 그냥 여기서 감싸주는 역할만 한다.
///
/// ⚠️ DI 쪽에서 이 이름으로 import 하니까
///     반드시 GetAllAssetsUseCase 로 맞춘다.
class GetAllAssetsUseCase {
  final KWRepository _repo;

  const GetAllAssetsUseCase(this._repo);

  Future<List<Asset>> call() {
    return _repo.getAllAssets();
  }
}

/// ------------------------------------------------------
/// 1) 자산 라이트 조회
/// ------------------------------------------------------
/// 지도 핀, 검색 결과 미리보기, 자산 카드 등에서
/// “이 자산 하나만 주세요” 할 때 쓰는 가장 가벼운 형태.
class GetAssetUseCase {
  final KWRepository _repo;

  const GetAssetUseCase(this._repo);

  Future<Asset?> call(String assetId) async {
    if (assetId.isEmpty) return null;
    return _repo.getAssetById(assetId);
  }
}

/// ------------------------------------------------------
/// 2) 자산 풀 디테일 조회
/// ------------------------------------------------------
///
/// AssetDetailVM 안에는:
///  - asset           : Asset (기본 정보)
///  - holdings[]      : 이 자산 밑에 매핑된 종목/지분
///  - ownerPersons[]  : 실제 소유자(본인/배우자 등) 요약
///  - filingMeta      : 신고서 id / 신고일자
///
/// 상세 페이지는 이거 한 번만 호출하면 끝.
class LoadAssetDetailUseCase {
  final KWRepository _repo;

  const LoadAssetDetailUseCase(this._repo);

  Future<AssetDetailVM?> call(String assetId) async {
    if (assetId.isEmpty) return null;
    return _repo.loadAssetDetail(assetId);
  }
}

/// ------------------------------------------------------
/// 3) 사람 기준 자산 목록
/// ------------------------------------------------------
///
/// personId → 이 사람이 신고한/소유한 자산들을 전부 뽑아오고 싶을 때.
/// 예: 사람 디테일 페이지에서 “보유 자산” 탭.
class LoadAssetsByPersonUseCase {
  final KWRepository _repo;

  const LoadAssetsByPersonUseCase(this._repo);

  Future<List<Asset>> call(String personId) async {
    if (personId.isEmpty) return const <Asset>[];
    return _repo.getAssetsByPerson(personId);
  }
}

/// ------------------------------------------------------
/// 4) 사람 기준 신고 타임라인
/// ------------------------------------------------------
///
/// ingest 시점에 이미
///   filing_by_person:<personId>
/// 인덱스를 저장해뒀으니까,
/// 여기서는 그걸 그대로 끌어다 쓰는 유즈케이스만 있으면 된다.
///
/// UI에서는 이렇게 쓰면 됨:
///   final filings = await loadFilingsByPersonUC(personId);
///   → List<FilingVM> 뿌리기
class LoadFilingsByPersonUseCase {
  final KWRepository _repo;

  const LoadFilingsByPersonUseCase(this._repo);

  Future<List<FilingVM>> call(String personId) async {
    if (personId.isEmpty) return const <FilingVM>[];
    return _repo.getFilingsByPerson(personId);
  }
}

/// ------------------------------------------------------
/// 5) 사람 스냅샷(헤더용)
/// ------------------------------------------------------
///
/// 사람 디테일 진입할 때 가장 먼저 필요한 건
///  - 이 사람 기본 정보(PersonVM)
///  - 이 사람이 가진 자산 개수 / 지역 힌트
///  - 가장 최근 신고일(있으면)
/// 같은 것들이다.
///
/// 이 유즈케이스는 그걸 “한 번에” 가져오도록 묶어둔 것.
/// 실제 구현은 리포지토리에서 여러 소스를 합칠 거라고 보면 됨.
class LoadPersonSnapshotUseCase {
  final KWRepository _repo;

  const LoadPersonSnapshotUseCase(this._repo);

  Future<PersonSnapshotVM?> call(String personId) async {
    if (personId.isEmpty) return null;
    return _repo.loadPersonSnapshot(personId);
  }
}
