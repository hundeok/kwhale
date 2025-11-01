// lib/core/di/kw_providers.dart
//
// Global DI wiring (Riverpod)
//
// 계층 구조:
//   0. AppConfig               런타임 설정/플래그/TTL 등
//   1. HiveService             로컬 Hive 핸들러
//   2. KWLocalDS               Hive box + 인덱스 접근자
//   3. KWIngestDS              seed json → Hive 적재/스냅샷
//   4. KWRepositoryImpl        로컬 스냅샷을 Domain DTO로 변환/조회
//   5. KWCacheDataSource       (TTL 캐시; 미래 확장)
//   6. BootstrapUseCase        앱 첫 구동시 데이터 준비
//   7. UseCase providers       화면 기능단위 유스케이스 주입
//   8. Screen-level providers  실제 위젯에서 watch()하는 high-level FutureProvider들
//
// 📌 규칙
// - 화면(UI)은 Repo 직접 접근 금지. 무조건 여기서 노출한 high-level provider만 watch.
// - 데이터가 화면에 필요하면 DTO/UseCase/Repo 쪽에 필드를 추가해서 끌어올린다.
//   (UI에서 mock/placeholder 절대 금지)
// - Provider 네이밍은 아래에서 정의한 이름만 사용. 바꾸지 말 것.
// - main()에서 HiveService / AppConfig / BootstrapUseCase를 overrideWithValue()
//   로 주입하면 prod 플로우 완성. override 안 한 테스트/스토리북은
//   여기 fallback 로직으로 안전하게 돌아간다.
//

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../services/hive_service.dart';
import '../common/kw_types.dart'; // BBox, GeoPin, *VM DTO들
import '../bridge/signal_bus.dart';

import '../../data/constants/index_keys.dart' show tileZoomDefault; // ✅ 지도 줌 기본값은 여기(공용 상수)에서만 가져온다
import '../../data/datasources/kw_local_ds.dart';
import '../../data/datasources/kw_ingest_ds.dart';
import '../../data/datasources/kw_cache_ds.dart';
import '../../data/repositories/kw_repository_impl.dart';
import '../../domain/entities/filing.dart';
import '../../domain/entities/asset.dart';
import '../../domain/repositories/kw_repository.dart';

// 유스케이스들 (최신 구조: domain/usecases/usecases.dart 에 묶여있음)
import '../../domain/usecases/usecases.dart'
    show
        // 대시보드/통계
        LoadDashboardSnapshotUseCase,
        LoadRealEstateStatsUseCase,
        LoadVehicleStatsUseCase,
        LoadTopHoldingsSectionUseCase,
        // 지도
        QueryMapBBoxUseCase,
        // 검색 (새 구조)
        SearchGlobalUseCase,
        // 자산
        GetAssetUseCase,
        LoadAssetDetailUseCase,
        GetAllAssetsUseCase,
        // 👇 인물 축
        LoadPersonSnapshotUseCase,
        GetPersonAssetsUseCase,
        GetPersonFilingsUseCase,
        // 👇 전체 신고서
        LoadAllFilingsUseCase,
        // 👇 새로 추가된 신고서 관련 유즈케이스
        LoadFilingsByPersonUseCase,
        LoadFilingDetailUseCase,
        ListFilingsUseCase;

// 부트스트랩 유즈케이스
import '../../domain/usecases/bootstrap_usecase.dart';

/// ─────────────────────────────────────────────────────────
/// 0. AppConfig
/// ─────────────────────────────────────────────────────────
final appConfigProvider = Provider<AppConfig>((ref) {
  return AppConfig.dev();
});

final appConfigFutureProvider =
    FutureProvider.autoDispose<AppConfig>((ref) async {
  ref.keepAlive();
  return AppConfig.initFromEnvironment();
});

/// ─────────────────────────────────────────────────────────
/// 1. HiveService
/// ─────────────────────────────────────────────────────────
final kwHiveServiceProvider = Provider<HiveService>((ref) {
  return HiveService();
});

/// ─────────────────────────────────────────────────────────
/// 2. Local DS (KWLocalDS)
/// ─────────────────────────────────────────────────────────
final kwLocalDsProvider =
    FutureProvider.autoDispose<KWLocalDS>((ref) async {
  // 👉 이 레벨은 앱 전체에서 공유해야 하니까 살려둔다
  ref.keepAlive();

  final hive = ref.watch(kwHiveServiceProvider);
  await hive.init(); // 멱등

  final ds = KWLocalDS(hive);
  await ds.init();
  return ds;
});

/// ─────────────────────────────────────────────────────────
/// 3. Ingest DS (KWIngestDS)
/// ─────────────────────────────────────────────────────────
final kwIngestProvider =
    FutureProvider.autoDispose<KWIngestDS>((ref) async {
  ref.keepAlive();

  final local = await ref.watch(kwLocalDsProvider.future);
  return KWIngestDS(local);
});

/// ─────────────────────────────────────────────────────────
/// 4. Repository (KWRepositoryImpl)
/// ─────────────────────────────────────────────────────────
final kwRepositoryProvider =
    FutureProvider.autoDispose<KWRepository>((ref) async {
  ref.keepAlive();

  final local = await ref.watch(kwLocalDsProvider.future);
  return KWRepositoryImpl(local);
});

/// ─────────────────────────────────────────────────────────
/// 5. Cache DS (KWCacheDataSource)
/// ─────────────────────────────────────────────────────────
final kwCacheProvider =
    FutureProvider.autoDispose<KWCacheDataSource>((ref) async {
  ref.keepAlive();

  final hive = ref.watch(kwHiveServiceProvider);
  await hive.init(); // 멱등
  final cfg = ref.watch(appConfigProvider);

  return KWCacheDataSource(
    box: hive.cacheBox,
    config: cfg,
  );
});

/// ─────────────────────────────────────────────────────────
/// 6. BootstrapUseCase
/// ─────────────────────────────────────────────────────────

// (1) 강제 override 버전
final bootstrapUseCaseProvider = Provider<BootstrapUseCase>((ref) {
  throw UnimplementedError(
    'bootstrapUseCaseProvider 기본 구현은 비워져 있습니다.\n'
    '→ main()에서 ProviderScope.overrides 로 overrideWithValue(...) 해주세요.\n'
    '→ override 없이 ref.watch()/ref.read() 하면 의도적으로 crash 납니다.',
  );
});

// (2) fallback / 안전조립 버전
final bootstrapUseCaseSafeProvider =
    FutureProvider.autoDispose<BootstrapUseCase>((ref) async {
  ref.keepAlive();

  final hive = ref.watch(kwHiveServiceProvider);
  await hive.init();

  final cfg = ref.watch(appConfigProvider);
  final local = await ref.watch(kwLocalDsProvider.future);
  final ingest = await ref.watch(kwIngestProvider.future);

  return BootstrapUseCase(
    hive: hive,
    config: cfg,
    local: local,
    ingest: ingest,
  );
});

// 실제 bootstrap 실행 + signalBus broadcast
final kwBootstrapProvider =
    FutureProvider.autoDispose<void>((ref) async {
  ref.keepAlive();

  // 1) override 된 게 있으면 그거, 없으면 우리가 조립한 safe
  BootstrapUseCase? uc;
  try {
    uc = ref.read(bootstrapUseCaseProvider);
  } catch (_) {
    uc = await ref.watch(bootstrapUseCaseSafeProvider.future);
  }

  await uc!(
    onStatus: (stage, progress) {
      // 진행중 신호 (sticky=false)
      try {
        final bus = ref.read(signalBusProvider);
        bus.emitType(
          'kwhale.bootstrap.progress',
          {
            'stage': stage,
            'progress': progress,
          },
          false,
        );
      } catch (_) {
        // signalBus 미연결 환경(테스트 등)에서는 무시
      }
    },
  );

  // 완료 신호 (sticky=true)
  try {
    final bus = ref.read(signalBusProvider);
    bus.emitType(
      'kwhale.bootstrap.ready',
      {
        'ts': DateTime.now().toUtc().toIso8601String(),
      },
      true,
    );
  } catch (_) {
    // optional
  }
});

/// ─────────────────────────────────────────────────────────
/// 7. UseCase providers
/// ─────────────────────────────────────────────────────────

// 대시보드 전체 스냅샷
final loadDashboardSnapshotUseCaseProvider =
    FutureProvider.autoDispose<LoadDashboardSnapshotUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return LoadDashboardSnapshotUseCase(repo);
});

// 부동산 지역 breakdown
final loadRealEstateStatsUseCaseProvider =
    FutureProvider.autoDispose<LoadRealEstateStatsUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return LoadRealEstateStatsUseCase(repo);
});

// 차량 통계
final loadVehicleStatsUseCaseProvider =
    FutureProvider.autoDispose<LoadVehicleStatsUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return LoadVehicleStatsUseCase(repo);
});

// 자산유형별 상위 보유 랭킹 섹션
final loadTopHoldingsSectionUseCaseProvider =
    FutureProvider.autoDispose<LoadTopHoldingsSectionUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return LoadTopHoldingsSectionUseCase(repo);
});

// 지도 BBox 클러스터
final queryMapBBoxUseCaseProvider =
    FutureProvider.autoDispose<QueryMapBBoxUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return QueryMapBBoxUseCase(repo);
});

// 🔁 전역 검색 (새 구조)
final searchGlobalUseCaseProvider =
    FutureProvider.autoDispose<SearchGlobalUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return SearchGlobalUseCase(repo);
});

// 단일 자산 라이트 조회
final getAssetUseCaseProvider =
    FutureProvider.autoDispose<GetAssetUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return GetAssetUseCase(repo);
});

// 자산 상세 풀 뷰 조회
final loadAssetDetailUseCaseProvider =
    FutureProvider.autoDispose<LoadAssetDetailUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return LoadAssetDetailUseCase(repo);
});

// ✅ 전체 자산 조회 (리스트 화면/필터 화면 공통 사용)
final getAllAssetsUseCaseProvider =
    FutureProvider.autoDispose<GetAllAssetsUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return GetAllAssetsUseCase(repo);
});

// 👇 인물 프로필/신고/자산 유즈케이스 3종
final loadPersonSnapshotUseCaseProvider =
    FutureProvider.autoDispose<LoadPersonSnapshotUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return LoadPersonSnapshotUseCase(repo);
});

final getPersonAssetsUseCaseProvider =
    FutureProvider.autoDispose<GetPersonAssetsUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return GetPersonAssetsUseCase(repo);
});

final getPersonFilingsUseCaseProvider =
    FutureProvider.autoDispose<GetPersonFilingsUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return GetPersonFilingsUseCase(repo);
});

// ✅ 전체 신고서 유즈케이스
final loadAllFilingsUseCaseProvider =
    FutureProvider.autoDispose<LoadAllFilingsUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return LoadAllFilingsUseCase(repo);
});

// ✅ (추가) 사람 기준 신고서 유즈케이스
final loadFilingsByPersonUseCaseProvider =
    FutureProvider.autoDispose<LoadFilingsByPersonUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return LoadFilingsByPersonUseCase(repo);
});

// ✅ (추가) 단일 신고서 디테일 유즈케이스
final loadFilingDetailUseCaseProvider =
    FutureProvider.autoDispose<LoadFilingDetailUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return LoadFilingDetailUseCase(repo);
});

// ✅ (추가) 조건부 신고서 리스트 유즈케이스
final listFilingsUseCaseProvider =
    FutureProvider.autoDispose<ListFilingsUseCase>((ref) async {
  ref.keepAlive();

  final repo = await ref.watch(kwRepositoryProvider.future);
  return ListFilingsUseCase(repo);
});

/// ─────────────────────────────────────────────────────────
/// Insights 전용 묶음 (대시보드 + 3종 홀딩 한 번에)
/// ─────────────────────────────────────────────────────────
class InsightsData {
  final DashboardSnapshotVM dash;
  final TopHoldingsSectionVM stocks;
  final TopHoldingsSectionVM crypto;
  final TopHoldingsSectionVM estate;

  const InsightsData({
    required this.dash,
    required this.stocks,
    required this.crypto,
    required this.estate,
  });
}

final kwInsightsDataProvider =
    FutureProvider.autoDispose<InsightsData>((ref) async {
  ref.keepAlive();

  // 1) 대시보드
  final dash = await ref.watch(kwDashboardProvider.future);

  // 2) 홀딩 유즈케이스 한 번만
  final uc = await ref.watch(loadTopHoldingsSectionUseCaseProvider.future);

  // 3) 3종
  final stocks = await uc(assetType: 'stock', limit: 100);
  // ✅ 실제 스키마는 digital_asset 이라서 여기서 매핑
  final crypto = await uc(assetType: 'digital_asset', limit: 100);
  final estate = await uc(assetType: 'building', limit: 100);

  return InsightsData(
    dash: dash,
    stocks: stocks,
    crypto: crypto,
    estate: estate,
  );
});

/// ─────────────────────────────────────────────────────────
/// 8. 화면 바인딩용 high-level providers
/// ─────────────────────────────────────────────────────────

// 홈 대시보드 전체 스냅샷 (DashboardSnapshotVM)
final kwDashboardProvider =
    FutureProvider.autoDispose<DashboardSnapshotVM>((ref) async {
  final uc =
      await ref.watch(loadDashboardSnapshotUseCaseProvider.future);
  return uc();
});

// 부동산 테이블용 (RealEstateStatsVM)
final kwRealEstateStatsProvider =
    FutureProvider.autoDispose<RealEstateStatsVM>((ref) async {
  final uc =
      await ref.watch(loadRealEstateStatsUseCaseProvider.future);
  return uc();
});

// 차량 통계 카드용 (VehicleStatsVM)
final kwVehicleStatsProvider =
    FutureProvider.autoDispose<VehicleStatsVM>((ref) async {
  final uc = await ref.watch(loadVehicleStatsUseCaseProvider.future);
  return uc();
});

// 특정 자산 타입 상위 보유 랭킹 섹션 (TopHoldingsSectionVM)
final kwTopHoldingsSectionProvider =
    FutureProvider.family.autoDispose<TopHoldingsSectionVM,
        ({String assetType, int limit})>((ref, args) async {
  final uc =
      await ref.watch(loadTopHoldingsSectionUseCaseProvider.future);
  return uc(
    assetType: args.assetType,
    limit: args.limit,
  );
});

/// 지도/BBox 파라미터 DTO (UI → provider.family 에 넘길 입력 모델)
class KwMapQueryParams {
  final double minLat;
  final double minLng;
  final double maxLat;
  final double maxLng;
  final int zoom;
  final String? typeName;

  const KwMapQueryParams(
    this.minLat,
    this.minLng,
    this.maxLat,
    this.maxLng, {
    this.zoom = tileZoomDefault,
    this.typeName,
  });
}

// 지도 클러스터 핀들 (List<GeoPin>)
final kwMapPinsProvider = FutureProvider.family
    .autoDispose<List<GeoPin>, KwMapQueryParams>((ref, p) async {
  final uc = await ref.watch(queryMapBBoxUseCaseProvider.future);
  return uc(
    bbox: BBox(p.minLat, p.minLng, p.maxLat, p.maxLng),
    zoom: p.zoom,
    typeName: p.typeName,
  );
});

// 🔁 전역 검색(SearchResult)
final kwSearchProvider =
    FutureProvider.family.autoDispose<SearchResult, String>(
        (ref, query) async {
  final uc = await ref.watch(searchGlobalUseCaseProvider.future);
  return uc(
    query,
    limitPerSection: 30,
  );
});

// 자산 라이트 프리뷰 (Asset?)
final kwAssetPreviewProvider =
    FutureProvider.family.autoDispose<Asset?, String>(
        (ref, assetId) async {
  final uc = await ref.watch(getAssetUseCaseProvider.future);
  return uc(assetId);
});

// 자산 풀 디테일 (AssetDetailVM?)
final kwAssetDetailProvider =
    FutureProvider.family.autoDispose<AssetDetailVM?, String>(
        (ref, assetId) async {
  final uc = await ref.watch(loadAssetDetailUseCaseProvider.future);
  return uc(assetId);
});

// ✅ 전체 자산 (List<Asset>)
final kwAllAssetsProvider =
    FutureProvider.autoDispose<List<Asset>>((ref) async {
  // ▶️ 대량 자산 한 번만 로드해두고 캐싱하고 싶어서 keepAlive
  ref.keepAlive();

  final uc = await ref.watch(getAllAssetsUseCaseProvider.future);
  return uc();
});

// 👇 인물 프로필 (PersonSnapshotVM?)
final kwPersonSnapshotProvider =
    FutureProvider.family.autoDispose<PersonSnapshotVM?, String>(
        (ref, personId) async {
  final uc = await ref.watch(loadPersonSnapshotUseCaseProvider.future);
  return uc(personId);
});

// 👇 인물 → 자산들 (List<Asset>)
final kwPersonAssetsProvider =
    FutureProvider.family.autoDispose<List<Asset>, String>(
        (ref, personId) async {
  final uc = await ref.watch(getPersonAssetsUseCaseProvider.future);
  return uc(personId);
});

// 👇 인물 → 신고서들
final kwPersonFilingsProvider =
    FutureProvider.family.autoDispose<List<FilingVM>, String>(
        (ref, personId) async {
  final uc = await ref.watch(getPersonFilingsUseCaseProvider.future);
  return uc(personId);
});

// ✅ 전체 신고서 (List<FilingVM>)
final kwAllFilingsProvider =
    FutureProvider.autoDispose<List<FilingVM>>((ref) async {
  final uc = await ref.watch(loadAllFilingsUseCaseProvider.future);
  return uc();
});

// ✅ (추가) 인물 기준 신고서 (LoadFilingsByPersonUseCase 직접 사용)
final kwPersonFilingsStrictProvider =
    FutureProvider.family.autoDispose<List<FilingVM>, String>(
        (ref, personId) async {
  final uc = await ref.watch(loadFilingsByPersonUseCaseProvider.future);
  return uc(personId);
});

// ✅ 단일 신고서 디테일 (usecase가 Filing을 주니까 그대로 노출)
final kwFilingDetailProvider =
    FutureProvider.family.autoDispose<Filing?, String>(
        (ref, filingId) async {
  final uc = await ref.watch(loadFilingDetailUseCaseProvider.future);
  return uc(filingId);
});

// ✅ 조건부 신고서 리스트 (usecase도 Filing 리스트라고 가정)
final kwFilingsListProvider =
    FutureProvider.autoDispose<List<Filing>>((ref) async {
  final uc = await ref.watch(listFilingsUseCaseProvider.future);
  return uc();
});

/// ─────────────────────────────────────────────────────────
/// 🔽 자산 리스트 파생용 (AssetListPage 등 공용으로 쓰기)
/// ─────────────────────────────────────────────────────────

// 1) Asset → RowVM 변환 소스
//
// 여기서 **핵심 변화**:
// - ingest 시점에 asset.assetKind 가 들어오면 그걸 1순위로 사용
//   (예: "deposit", "security", "digital_asset", "real_estate_land", ...)
// - 그게 없으면 예전처럼 typeName / category 문자열에서 추정
final kwAssetRowVmSourceProvider = Provider<List<AssetRowVM>>((ref) {
  final asyncRaw = ref.watch(kwAllAssetsProvider);
  return asyncRaw.maybeWhen(
    data: (raw) {
      return raw.map((a) {
        // ❗️새 스키마: ingest 때 붙인 표준 축
        final schemaKind = a.assetKind?.toLowerCase() ?? '';

        final declared = a.declaredPeriod;
        final yearStr = (declared.isNotEmpty && declared.length >= 4)
            ? declared.substring(0, 4)
            : '미상';

        return AssetRowVM(
          id: a.id,
          title: a.detail?.isNotEmpty == true
              ? a.detail!
              : (a.typeName.isNotEmpty ? a.typeName : '이름 없는 자산'),
          subtitle: a.address,
          owner: a.owner.isNotEmpty ? a.owner : '미상',
          amount: a.valuation,
          // ← 여기서부터는 스키마 우선, 없으면 구방식
          kind: _mapAssetKindFromSchema(
            schemaKind,
            fallbackRaw: a.typeName,
            fallbackCat: a.category,
          ),
          year: yearStr,
        );
      }).toList(growable: false);
    },
    orElse: () => const [],
  );
});

// 2) 연도 목록
final kwAssetYearsProvider = Provider<List<String>>((ref) {
  final list = ref.watch(kwAssetRowVmSourceProvider);
  final set = <String>{};
  for (final e in list) {
    set.add(e.year);
  }
  final years = set.toList()
    ..sort((a, b) {
      if (a == '미상') return 1;
      if (b == '미상') return -1;
      return b.compareTo(a);
    });
  return ['전체', ...years];
});

// 3) 필터 파라미터
class AssetListQuery {
  const AssetListQuery({
    required this.kind,
    required this.year,
    required this.sort,
    required this.query,
  });

  final AssetKind kind;
  final String year;
  final AssetSort sort;
  final String query;

  @override
  bool operator ==(Object other) {
    return other is AssetListQuery &&
        other.kind == kind &&
        other.year == year &&
        other.sort == sort &&
        other.query == query;
  }

  @override
  int get hashCode => Object.hash(kind, year, sort, query);
}

// 4) 필터만 적용한 리스트
final kwAssetListFilteredProvider =
    Provider.family<List<AssetRowVM>, AssetListQuery>((ref, q) {
  final src = ref.watch(kwAssetRowVmSourceProvider);
  List<AssetRowVM> list = src;

  // 타입 필터
  if (q.kind != AssetKind.all) {
    list = list.where((e) => e.kind == q.kind).toList();
  }
  // 연도 필터
  if (q.year != '전체') {
    list = list.where((e) => e.year == q.year).toList();
  }
  // 검색어 필터
  if (q.query.isNotEmpty) {
    final qq = q.query.toLowerCase();
    list = list.where((e) {
      return e.title.toLowerCase().contains(qq) ||
          (e.subtitle?.toLowerCase().contains(qq) ?? false) ||
          e.owner.toLowerCase().contains(qq);
    }).toList();
  }

  // 정렬
  list.sort((a, b) {
    switch (q.sort) {
      case AssetSort.amountDesc:
        return b.amount.compareTo(a.amount);
      case AssetSort.amountAsc:
        return a.amount.compareTo(b.amount);
      case AssetSort.nameAsc:
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    }
  });

  return list;
});

// 5) 페이지네이션까지 포함
class AssetListViewArgs {
  const AssetListViewArgs({
    required this.query,
    required this.visibleCount,
  });

  final AssetListQuery query;
  final int visibleCount;

  @override
  bool operator ==(Object other) {
    return other is AssetListViewArgs &&
        other.visibleCount == visibleCount &&
        other.query == query;
  }

  @override
  int get hashCode => Object.hash(query, visibleCount);
}

class AssetListPageVM {
  const AssetListPageVM({
    required this.items,
    required this.total,
    required this.hasMore,
    required this.left,
  });

  final List<AssetRowVM> items;
  final int total;
  final bool hasMore;
  final int left;
}

final kwAssetListPagedProvider =
    Provider.family<AssetListPageVM, AssetListViewArgs>((ref, args) {
  final full = ref.watch(kwAssetListFilteredProvider(args.query));
  if (full.isEmpty) {
    return const AssetListPageVM(
      items: [],
      total: 0,
      hasMore: false,
      left: 0,
    );
  }

  final take = args.visibleCount;
  final slice = full.length <= take ? full : full.sublist(0, take);
  final hasMore = full.length > take;
  final left = hasMore ? (full.length - slice.length) : 0;

  return AssetListPageVM(
    items: slice,
    total: full.length,
    hasMore: hasMore,
    left: left,
  );
});

// ── 자산 리스트용 enum/VM (UI에서 다시 안 만들게 여기서 고정)
//
// 🔁 여기서 실제로 화면에 보이는 축은 다음과 같이 고정한다:
//   - all         : 전체
//   - deposit     : 예금
//   - securities  : 증권
//   - crypto      : 코인/디지털자산
//   - liability   : 채무
//   - land        : 토지
//   - building    : 건물
//   - other       : 기타
//
// ingest 에서 넘어오는 원시 문자열은 여기서만 enum 으로 바꾼다.
enum AssetKind {
  all,
  deposit,
  securities,
  crypto,
  liability,
  land,
  building,
  other,
}

enum AssetSort { amountDesc, amountAsc, nameAsc }

class AssetRowVM {
  final String id;
  final String title;
  final String? subtitle;
  final String owner;
  final num amount;
  final AssetKind kind;
  final String year;

  const AssetRowVM({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.owner,
    required this.amount,
    required this.kind,
    required this.year,
  });
}

/// ─────────────────────────────────────────────────────────
/// 🧠 새 스키마 대응용 kind 매퍼
///
/// ingest 에서 이미
///   "예금" → deposit
///   "증권" → security
///   "가상자산" → digital_asset
///   "채무" → liability
///   "토지" → real_estate_land
///   "건물" → real_estate_building
/// 로 박아뒀다는 전제에서, 여기서는 그걸 UI enum 으로만 바꾼다.
/// 없거나 구버전이면 기존 heuristic 으로 폴백.
/// ─────────────────────────────────────────────────────────
AssetKind _mapAssetKindFromSchema(
  String schemaKind, {
  String? fallbackRaw,
  String? fallbackCat,
}) {
  switch (schemaKind) {
    case 'deposit':
      return AssetKind.deposit;
    case 'security':
      return AssetKind.securities;
    case 'digital_asset':
      return AssetKind.crypto;
    case 'liability':
      return AssetKind.liability;
    case 'real_estate_land':
      return AssetKind.land;
    case 'real_estate_building':
      return AssetKind.building;
    case 'other':
      return AssetKind.other;
  }

  // ── 여기부터는 구 덤프 폴백 (기존 코드 살림)
  final raw = (fallbackRaw?.isNotEmpty == true
          ? fallbackRaw!
          : (fallbackCat ?? ''))
      .toLowerCase();

  // 토지
  if (raw.contains('토지') ||
      raw.contains('land') ||
      raw.contains('대지') ||
      raw.contains('임야')) {
    return AssetKind.land;
  }

  // 건물
  if (raw.contains('건물') ||
      raw.contains('building') ||
      raw.contains('아파트') ||
      raw.contains('오피스텔')) {
    return AssetKind.building;
  }

  // 부동산(뭉뚱그려진) 케이스 → 일단 건물로
  if (raw.contains('real') ||
      raw.contains('estate') ||
      raw.contains('부동산')) {
    return AssetKind.building;
  }

  // 예금/현금성
  if (raw.contains('예금') ||
      raw.contains('deposit') ||
      raw.contains('cash') ||
      raw.contains('현금')) {
    return AssetKind.deposit;
  }

  // 채무
  if (raw.contains('채무') ||
      raw.contains('부채') ||
      raw.contains('loan') ||
      raw.contains('liab')) {
    return AssetKind.liability;
  }

  // 증권
  if (raw.contains('stock') ||
      raw.contains('sec') ||
      raw.contains('equity') ||
      raw.contains('share') ||
      raw.contains('증권')) {
    return AssetKind.securities;
  }

  // 코인/디지털
  if (raw.contains('crypto') ||
      raw.contains('coin') ||
      raw.contains('bitcoin') ||
      raw.contains('token') ||
      raw.contains('가상') ||
      raw.contains('디지털')) {
    return AssetKind.crypto;
  }

  return AssetKind.other;
}
