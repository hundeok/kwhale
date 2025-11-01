// lib/domain/usecases/query_map_bbox_usecase.dart

import '../repositories/kw_repository.dart';
import '../../core/common/kw_types.dart';
import '../../data/constants/index_keys.dart'; // tileZoomDefault 등

/// 지도 화면 / 클러스터 핀 데이터 로드 유스케이스.
///
/// 역할:
/// - UI에서 현재 지도 뷰포트(BBox)와 줌을 넘기면
///   repo.queryMapByBBox(...)를 호출해서 GeoPin 리스트를 받는다.
/// - 여기서 한 번 더 "지도에서 바로 쓰기 좋은 상태"로 정리/필터링해 준다.
///   => presentation 쪽은 핀을 그대로 찍기만 하면 됨.
class QueryMapBBoxUseCase {
  final KWRepository _repo;

  const QueryMapBBoxUseCase(this._repo);

  /// [bbox] : 현재 지도 화면의 경계(minLat,minLng,maxLat,maxLng)
  /// [zoom] : 타일 줌 레벨 (기본 tileZoomDefault)
  /// [typeName] : 특정 자산 타입만 보고 싶으면 넘김(없으면 전체)
  Future<List<GeoPin>> call({
    required BBox bbox,
    int zoom = tileZoomDefault,
    String? typeName,
  }) async {
    // 1) bbox 정규화 (min/max 뒤바뀌어도 안전하게)
    final normBBox = _normalizeBBox(bbox);

    // 2) 줌 레벨 방어
    final safeZoom = _clampZoom(zoom);

    // 3) 실제 repo 호출
    final rawPins = await _repo.queryMapByBBox(
      normBBox,
      zoom: safeZoom,
      typeName: typeName,
    );

    // 4) 후처리:
    //    - lat/lng 유효하지 않은 핀 제외
    //    - count==0 인덱스성 잡음 제거
    //    - 필요 시 totalValuation 음수/이상치 컷 등도 여기서 가능
    final cleaned = rawPins.where((p) {
      final okLat = p.lat.isFinite;
      final okLng = p.lng.isFinite;
      final okCount = p.count > 0;
      return okLat && okLng && okCount;
    }).toList(growable: false);

    return cleaned;
  }

  // bbox가 뒤집혀 들어와도 정방향(min<max)으로 교정해서 돌려준다.
  BBox _normalizeBBox(BBox b) {
    final loLat = b.minLat < b.maxLat ? b.minLat : b.maxLat;
    final hiLat = b.minLat < b.maxLat ? b.maxLat : b.minLat;
    final loLng = b.minLng < b.maxLng ? b.minLng : b.maxLng;
    final hiLng = b.minLng < b.maxLng ? b.maxLng : b.minLng;
    return BBox(loLat, loLng, hiLat, hiLng);
  }

  // 줌레벨이 말도 안 되는 값으로 들어오는 걸 방어.
  // 인덱스가 tileZoomDefault(12) 기준으로만 있다면,
  // 그냥 무조건 12로 고정해도 되지만,
  // 일단은 적당히 4~20 클램프.
  int _clampZoom(int z) {
    if (z < 4) return 4;
    if (z > 20) return 20;
    return z;
  }
}
