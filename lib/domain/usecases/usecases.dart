// lib/domain/usecases/usecases.dart
//
// 하나만 import해서 모든 유즈케이스를 쓰고 싶을 때를 위한 barrel.
// 예)
//   import 'package:app/domain/usecases/usecases.dart';
//   final uc = LoadDashboardSnapshotUseCase(...);

export 'dashboard_usecases.dart'
    show
        LoadDashboardSnapshotUseCase,
        LoadRealEstateStatsUseCase,
        LoadVehicleStatsUseCase,
        LoadTopHoldingsSectionUseCase;

export 'map_usecase.dart' show QueryMapBBoxUseCase;

export 'search_usecase.dart' show SearchGlobalUseCase;

export 'asset_usecases.dart'
    show
        GetAssetUseCase,
        LoadAssetDetailUseCase,
        GetAllAssetsUseCase; // ✅ 전체 자산 조회도 노출

// 👇 인물 축
export 'person_usecases.dart'
    show
        LoadPersonSnapshotUseCase,
        GetPersonAssetsUseCase,
        GetPersonFilingsUseCase;

// 👇 신고서 축
export 'filing_usecase.dart'
    show
        LoadAllFilingsUseCase,
        LoadFilingsByPersonUseCase,
        LoadFilingDetailUseCase,
        ListFilingsUseCase;
