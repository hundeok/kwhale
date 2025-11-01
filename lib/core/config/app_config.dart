// lib/core/config/app_config.dart
import 'dart:async';

/// AppConfig
/// - 전역 런타임 설정/플래그/TTL 모음
/// - ProviderScope에서 override해서 주입 (kw_providers.dart 참고)
///
/// 역할 분리:
///   - AppConfig  = 앱 동작 플래그, TTL, 기능 토글 등 "비밀 아님" 설정
///   - AppSecrets = API 키/시크릿 등 민감 정보 (secure storage 등으로 따로)
///
/// 우선순위 소스:
///   1) --dart-define 으로 전달된 환경변수(CI/CD, .env 변환 결과)
///   2) fallback 프리셋(dev()/staging()/prod())
///
/// main()에서:
///   final hive = HiveService(); await hive.init();
///   final cfg  = await AppConfig.initFromEnvironment();
///   runApp(
///     ProviderScope(
///       overrides: [
///         kwHiveServiceProvider.overrideWithValue(hive),
///         appConfigProvider.overrideWithValue(cfg),
///       ],
///       child: KWhaleApp(),
///     ),
///   );
///
/// 변경사항:
/// - prod 환경에서 API_BASE가 비어있으면 이제 강제 fail-fast.
///   (예전엔 'https://api.kwhale.example' 같은 애매한 기본값으로 돌아감)
///   실수로 서버 없이 prod 빌드 떠서 사용자 배포되는 걸 방지.
class AppConfig {
  /// 환경 구분 (예: 'dev' | 'staging' | 'prod')
  final String env;

  /// API 엔드포인트 베이스 (null이면 로컬/offline 모드)
  final Uri? apiBase;

  // ─────────────────────────────────
  // 시드 데이터 / 부트스트랩 정책
  // ─────────────────────────────────

  /// 이 빌드가 기대하는 시드 데이터셋 버전.
  /// ex) "2025-01-alpha", "prod-2025-02-10"
  ///
  /// kwBootstrapProvider에서
  ///   - local.getSeedMeta()?.version 과 비교하거나
  ///   - 최초 ingest 이후 SeedMeta 기록 시 사용
  final String seedVersion;

  /// 데이터셋에 대한 간단한 해시/아이디.
  ///   - 무결성 확인 / 어떤 덤프인지 추적
  ///   - 사람이 봐도 되는 정도의 식별자면 충분 (git short sha 등)
  final String datasetHash;

  // ─────────────────────────────────
  // TTL 설정 (로컬 캐시 만료 기준)
  //
  //   ttlPerson    : Person 상세 캐시
  //   ttlHolding   : 보유내역/자산목록 캐시
  //   ttlSearch    : 검색결과 캐시
  //   ttlDashboard : 대시보드 스냅샷 캐시
  //
  // dart-define 에서는 "분 단위" 정수로 받아서 Duration으로 변환한다.
  // ─────────────────────────────────
  final Duration ttlPerson;
  final Duration ttlHolding;
  final Duration ttlSearch;
  final Duration ttlDashboard;

  // ─────────────────────────────────
  // Feature flags (런타임 토글)
  // ─────────────────────────────────
  final bool featureMap;       // 지도 탭 / 맵뷰 노출 여부
  final bool featureNews;      // 뉴스/공시 섹션 노출 여부
  final bool featureFilters;   // 필터/정렬 UI 허용 여부
  final bool featurePaywall;   // 페이월/구독 화면 노출(강제 테스트용)
  final bool featureAds;       // 광고 셀 렌더링 허용 여부(구독자는 어차피 숨김)

  // ─────────────────────────────────
  // UI/UX 파라미터
  // ─────────────────────────────────
  final Duration searchDebounce; // 검색 텍스트필드 디바운스
  final int pageSize;            // 기본 페이지 단위 (리스트 등)

  // ─────────────────────────────────
  // Logging
  // 'verbose' | 'debug' | 'info' | 'warning' | 'error' ...
  // ─────────────────────────────────
  final String logLevel;

  const AppConfig({
    required this.env,
    this.apiBase,
    required this.seedVersion,
    required this.datasetHash,
    this.ttlPerson = const Duration(hours: 24),
    this.ttlHolding = const Duration(hours: 1),
    this.ttlSearch = const Duration(minutes: 15),
    this.ttlDashboard = const Duration(minutes: 5),
    this.featureMap = true,
    this.featureNews = true,
    this.featureFilters = true,
    this.featurePaywall = true,
    this.featureAds = true,
    this.searchDebounce = const Duration(milliseconds: 250),
    this.pageSize = 30,
    this.logLevel = 'info',
  });

  // ─────────────────────────────────
  // copyWith: 런타임 오버라이드/테스트에 유용
  // ─────────────────────────────────
  AppConfig copyWith({
    String? env,
    Uri? apiBase,
    String? seedVersion,
    String? datasetHash,
    Duration? ttlPerson,
    Duration? ttlHolding,
    Duration? ttlSearch,
    Duration? ttlDashboard,
    bool? featureMap,
    bool? featureNews,
    bool? featureFilters,
    bool? featurePaywall,
    bool? featureAds,
    Duration? searchDebounce,
    int? pageSize,
    String? logLevel,
  }) {
    return AppConfig(
      env: env ?? this.env,
      apiBase: apiBase ?? this.apiBase,
      seedVersion: seedVersion ?? this.seedVersion,
      datasetHash: datasetHash ?? this.datasetHash,
      ttlPerson: ttlPerson ?? this.ttlPerson,
      ttlHolding: ttlHolding ?? this.ttlHolding,
      ttlSearch: ttlSearch ?? this.ttlSearch,
      ttlDashboard: ttlDashboard ?? this.ttlDashboard,
      featureMap: featureMap ?? this.featureMap,
      featureNews: featureNews ?? this.featureNews,
      featureFilters: featureFilters ?? this.featureFilters,
      featurePaywall: featurePaywall ?? this.featurePaywall,
      featureAds: featureAds ?? this.featureAds,
      searchDebounce: searchDebounce ?? this.searchDebounce,
      pageSize: pageSize ?? this.pageSize,
      logLevel: logLevel ?? this.logLevel,
    );
  }

  // ─────────────────────────────────
  // 프리셋 팩토리: fallback 기본값
  // (override 안 된 상태에서 storybook/dev 돌릴 때 유용)
  // ─────────────────────────────────

  /// 로컬 개발용 (API 없이 로컬 Hive / assets seed만 사용)
  factory AppConfig.dev() {
    return const AppConfig(
      env: 'dev',
      apiBase: null, // offline/local seed mode
      seedVersion: 'dev-local',
      datasetHash: 'local-dev-hash',
      ttlPerson: Duration(minutes: 30),
      ttlHolding: Duration(minutes: 30),
      ttlSearch: Duration(minutes: 10),
      ttlDashboard: Duration(minutes: 5),
      featureMap: true,
      featureNews: true,
      featureFilters: true,
      featurePaywall: true,
      featureAds: true,
      searchDebounce: Duration(milliseconds: 200),
      pageSize: 30,
      logLevel: 'debug',
    );
  }

  /// 스테이징(테스트 서버 붙는 환경)
  factory AppConfig.staging({Uri? apiBase}) {
    return AppConfig(
      env: 'staging',
      apiBase: apiBase,
      seedVersion: 'staging-default',
      datasetHash: 'staging-hash',
      ttlPerson: const Duration(hours: 6),
      ttlHolding: const Duration(hours: 2),
      ttlSearch: const Duration(minutes: 10),
      ttlDashboard: const Duration(minutes: 5),
      featureMap: true,
      featureNews: true,
      featureFilters: true,
      featurePaywall: true,
      featureAds: true,
      searchDebounce: const Duration(milliseconds: 250),
      pageSize: 30,
      logLevel: 'info',
    );
  }

  /// 프로덕션용 (TTL 길게, 로그 레벨 낮게)
  factory AppConfig.prod({required Uri apiBase}) {
    return AppConfig(
      env: 'prod',
      apiBase: apiBase,
      seedVersion: 'prod-default',
      datasetHash: 'prod-hash',
      ttlPerson: const Duration(hours: 24),
      ttlHolding: const Duration(hours: 1),
      ttlSearch: const Duration(minutes: 15),
      ttlDashboard: const Duration(minutes: 5),
      featureMap: true,
      featureNews: true,
      featureFilters: true,
      featurePaywall: true,
      featureAds: true,
      searchDebounce: const Duration(milliseconds: 300),
      pageSize: 30,
      logLevel: 'warning',
    );
  }

  // ─────────────────────────────────
  // initFromEnvironment()
  //
  // .env(example) → CI에서 --dart-define 으로 주입 →
  // 여기서 읽어서 AppConfig 완성.
  //
  // dart-define 키 가이드:
  //
  //   KWH_ENV                 = dev | staging | prod
  //   API_BASE                = https://api.kwhale.domain
  //
  //   LOG_LEVEL               = debug / info / warning / error
  //
  //   TTL_PERSON_MIN          = 60
  //   TTL_HOLDING_MIN         = 60
  //   TTL_SEARCH_MIN          = 15
  //   TTL_DASHBOARD_MIN       = 5
  //
  //   FEATURE_MAP             = true
  //   FEATURE_NEWS            = true
  //   FEATURE_FILTERS         = true
  //   FEATURE_PAYWALL         = true
  //   FEATURE_ADS             = true
  //
  //   SEARCH_DEBOUNCE_MS      = 250
  //   PAGE_SIZE               = 30
  //
  //   SEED_VERSION            = 2025-01-alpha
  //   DATASET_HASH            = 9fc1b2c
  //
  // 민감 키(거래소 API, OpenAI 키 등)는 절대 여기 넣지 말고
  // AppSecrets 같은 별도 관리로 돌린다.
  // ─────────────────────────────────
  static Future<AppConfig> initFromEnvironment() async {
    // 1. env / apiBase / logLevel
    const envStr = String.fromEnvironment('KWH_ENV', defaultValue: 'dev');
    const apiBaseStr = String.fromEnvironment('API_BASE', defaultValue: '');
    const logLevelStr =
        String.fromEnvironment('LOG_LEVEL', defaultValue: 'info');

    // 2. 시드 메타
    const seedVerStr =
        String.fromEnvironment('SEED_VERSION', defaultValue: 'dev-local');
    const datasetHashStr =
        String.fromEnvironment('DATASET_HASH', defaultValue: 'local-dev-hash');

    // 3. TTL (분 단위 int로 넘어온 값을 Duration으로 변환)
    final ttlPersonMin = _parseDurationMinutes(
      const String.fromEnvironment(
          'TTL_PERSON_MIN',
          defaultValue: '1440'), // 24h
      fallbackMinutes: 1440,
    );
    final ttlHoldingMin = _parseDurationMinutes(
      const String.fromEnvironment('TTL_HOLDING_MIN', defaultValue: '60'),
      fallbackMinutes: 60,
    );
    final ttlSearchMin = _parseDurationMinutes(
      const String.fromEnvironment('TTL_SEARCH_MIN', defaultValue: '15'),
      fallbackMinutes: 15,
    );
    final ttlDashboardMin = _parseDurationMinutes(
      const String.fromEnvironment('TTL_DASHBOARD_MIN', defaultValue: '5'),
      fallbackMinutes: 5,
    );

    // 4. Feature flags
    final featureMapFlag = _parseBool(
      const String.fromEnvironment('FEATURE_MAP', defaultValue: 'true'),
      fallback: true,
    );
    final featureNewsFlag = _parseBool(
      const String.fromEnvironment('FEATURE_NEWS', defaultValue: 'true'),
      fallback: true,
    );
    final featureFiltersFlag = _parseBool(
      const String.fromEnvironment('FEATURE_FILTERS', defaultValue: 'true'),
      fallback: true,
    );
    final featurePaywallFlag = _parseBool(
      const String.fromEnvironment('FEATURE_PAYWALL', defaultValue: 'true'),
      fallback: true,
    );
    final featureAdsFlag = _parseBool(
      const String.fromEnvironment('FEATURE_ADS', defaultValue: 'true'),
      fallback: true,
    );

    // 5. UI 파라미터
    final debounceMs = _parseInt(
      const String.fromEnvironment('SEARCH_DEBOUNCE_MS',
          defaultValue: '250'),
      fallback: 250,
    );
    final pgSize = _parseInt(
      const String.fromEnvironment('PAGE_SIZE', defaultValue: '30'),
      fallback: 30,
    );

    // 6. apiBase Uri? 파싱
    final Uri? apiBaseUri =
        apiBaseStr.trim().isEmpty ? null : Uri.tryParse(apiBaseStr.trim());

    // 7. env 기반 preset 하나 고르고, 그걸 override 베이스로 쓴다.
    //    인지 가능한 값 아니면 dev로 fallback.
    AppConfig base;
    switch (envStr) {
      case 'prod':
        // prod는 apiBaseUri 필수. 없으면 즉시 fail-fast.
        if (apiBaseUri == null) {
          throw StateError(
            'AppConfig.initFromEnvironment(): '
            'API_BASE must be provided for prod builds.',
          );
        }
        base = AppConfig.prod(apiBase: apiBaseUri);
        break;
      case 'staging':
        base = AppConfig.staging(apiBase: apiBaseUri);
        break;
      case 'dev':
      default:
        base = AppConfig.dev().copyWith(apiBase: apiBaseUri);
        break;
    }

    // 8. override (dart-define 값이 최우선)
    return base.copyWith(
      env: envStr,
      apiBase: apiBaseUri,
      seedVersion: seedVerStr,
      datasetHash: datasetHashStr,
      ttlPerson: Duration(minutes: ttlPersonMin),
      ttlHolding: Duration(minutes: ttlHoldingMin),
      ttlSearch: Duration(minutes: ttlSearchMin),
      ttlDashboard: Duration(minutes: ttlDashboardMin),
      featureMap: featureMapFlag,
      featureNews: featureNewsFlag,
      featureFilters: featureFiltersFlag,
      featurePaywall: featurePaywallFlag,
      featureAds: featureAdsFlag,
      searchDebounce: Duration(milliseconds: debounceMs),
      pageSize: pgSize,
      logLevel: logLevelStr,
    );
  }

  /// 옛 코드 호환(레거시 init()). 지금은 dev 프리셋만 줌.
  /// 새 코드에서는 initFromEnvironment() 사용 추천.
  static Future<AppConfig> init() async {
    return AppConfig.dev();
  }

  @override
  String toString() {
    return 'AppConfig('
        'env:$env apiBase:$apiBase '
        'seedVersion:$seedVersion datasetHash:$datasetHash '
        'ttlPerson:${ttlPerson.inMinutes}m '
        'ttlHolding:${ttlHolding.inMinutes}m '
        'ttlSearch:${ttlSearch.inMinutes}m '
        'ttlDashboard:${ttlDashboard.inMinutes}m '
        'featureMap:$featureMap '
        'featureNews:$featureNews '
        'featureFilters:$featureFilters '
        'featurePaywall:$featurePaywall '
        'featureAds:$featureAds '
        'debounceMs:${searchDebounce.inMilliseconds} '
        'pageSize:$pageSize '
        'log:$logLevel'
        ')';
  }

  // ─────────────────────────────────
  // 내부 파서 유틸
  // ─────────────────────────────────
  static int _parseDurationMinutes(
    String raw, {
    required int fallbackMinutes,
  }) {
    final v = int.tryParse(raw.trim());
    if (v == null || v < 0) return fallbackMinutes;
    return v;
  }

  static bool _parseBool(
    String raw, {
    required bool fallback,
  }) {
    final s = raw.trim().toLowerCase();
    if (s == 'true' || s == '1' || s == 'yes' || s == 'on') return true;
    if (s == 'false' || s == '0' || s == 'no' || s == 'off') return false;
    return fallback;
  }

  static int _parseInt(
    String raw, {
    required int fallback,
  }) {
    final v = int.tryParse(raw.trim());
    return (v == null) ? fallback : v;
  }
}
