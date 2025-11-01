// lib/data/constants/index_keys.dart
//
// 공용 인덱스 키 프리픽스 / 로컬 인덱싱 관련 상수.
// KWLocalDS (로컬 Hive 인덱스 빌드)와
// KWRepositoryImpl (조회 로직) 양쪽에서 같이 쓴다.
//
// ❗️주의
// - 절대 각 파일에서 문자열 하드코딩하지 말 것.
// - 여기서만 prefix를 추가/변경하고, 나머지는 import 해서 사용한다.

// ───────────────────────────────────────────────────────────
// Person 관련
// ───────────────────────────────────────────────────────────

/// person_by_org:<normalizedOrg>
///   -> [personId, ...]
const String idxPersonByOrgPrefix = 'idx_person_by_org:';

// ───────────────────────────────────────────────────────────
// Asset 관련
// ───────────────────────────────────────────────────────────

/// idx_asset_by_type:<assetType>
///   -> [assetId, ...]
const String idxAssetByTypePrefix = 'idx_asset_by_type:';

/// idx_asset_by_type_date:<assetType>:<yyyymm>
///   -> [assetId, ...]
const String idxAssetByTypeDatePrefix = 'idx_asset_by_type_date:';

/// asset_by_person:<personId>
///   -> [assetId, ...]
const String idxAssetByPersonPrefix = 'asset_by_person:';

// ───────────────────────────────────────────────────────────
// Holding 관련
// ───────────────────────────────────────────────────────────

/// hold_by_asset:<assetId>
///   -> [holdingId, ...]
const String idxHoldByAssetPrefix = 'hold_by_asset:';

/// holding_by_person:<personId>
///   -> [holdingId, ...]
const String idxHoldingByPersonPrefix = 'holding_by_person:';

// ───────────────────────────────────────────────────────────
// Filing 관련 (⚠️ 새로 추가)
// ───────────────────────────────────────────────────────────

/// filing_by_person:<personId>
///   -> [filingId, ...]
///
/// KWLocalDS.bufferParsedRow(...) 에서
///   _idxBatch['$idxFilingByPersonPrefix${r.person.id}'] 에 filingId 를 넣어주고,
/// KWRepositoryImpl.listFilingsByPerson(...) 에서 이 인덱스를 먼저 소비한다.
const String idxFilingByPersonPrefix = 'filing_by_person:';

// ───────────────────────────────────────────────────────────
// Geo / 지도 관련
// ───────────────────────────────────────────────────────────

/// idx_geo_tile:<z>/<x>/<y>
///   -> [assetId, ...] (좌표 찍힌 부동산 자산들)
const String idxGeoByTilePrefix = 'idx_geo_tile:';

/// 기본 타일 줌 레벨 (지도 클러스터 인덱스에서 사용)
const int tileZoomDefault = 12;
