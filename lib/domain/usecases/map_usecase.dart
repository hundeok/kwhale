// lib/domain/usecases/map_usecases.dart
//
// 지도 / 클러스터 핀 유즈케이스 모음
//
// 목적:
// - 지도 탭 / 자산 맵 화면에서 현재 뷰포트(BBox)에 해당하는 핀(GeoPin[])만
//   깔끔하게 받아오도록 얇은 유즈케이스를 제공.
// - 프레젠테이션 레이어는 KWRepository를 몰라도 되고,
//   이 유즈케이스만 DI 받아서 call(...) 하면 된다.
//
// by dorabang 🐸

import '../repositories/kw_repository.dart';
import '../../core/common/kw_types.dart';
import '../../data/constants/index_keys.dart'; // tileZoomDefault

/// ===============================
/// 1. BBox → GeoPin[] 기본형
/// ===============================
///
/// 한 마디로:
///   "이 bbox 안에 있는 신고 자산들, 타일 단위로 모아줘"
///
/// - bbox    : 현재 지도 화면 경계 (minLat, minLng, maxLat, maxLng)
/// - zoom    : 타일 줌 레벨 (기본은 프로젝트 공통 tileZoomDefault)
/// - typeName: 특정 자산 타입만 보고 싶을 때 (예: "building", "realEstate", "digitalAssets"...)
///
/// 리턴:
///   List<GeoPin>
///   각 GeoPin 은
///    - lat / lng (타일 대표 좌표)
///    - count (이 타일에 있는 자산 수)
///    - totalValuation (이 타일 자산들의 신고가치 합계)
class QueryMapBBoxUseCase {
  final KWRepository _repo;

  const QueryMapBBoxUseCase(this._repo);

  Future<List<GeoPin>> call({
    required BBox bbox,
    int? zoom,
    String? typeName,
  }) async {
    // 줌은 안 넘기면 공통값
    final z = zoom ?? tileZoomDefault;

    // 타입은 공백이면 무시
    final tn = (typeName != null && typeName.trim().isNotEmpty)
        ? typeName.trim()
        : null;

    return _repo.queryMapByBBox(
      bbox,
      zoom: z,
      typeName: tn,
    );
  }
}
