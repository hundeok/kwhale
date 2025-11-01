// lib/domain/usecases/bootstrap_usecase.dart

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/hive_service.dart';
import '../../core/config/app_config.dart';
import '../../data/datasources/kw_local_ds.dart';
import '../../data/datasources/kw_ingest_ds.dart';
import '../../domain/entities/meta.dart';

/// BootstrapUseCase
///
/// 앱 기동 시 1회(or 재개 시 필요할 때) 실행해서
/// 로컬 DB(Hive)와 시드 데이터(kwhale_data.json)를 동기화한다.
///
/// 하는 일:
/// 1. HiveService 는 이미 init() 끝났다고 가정 (main() 선행)
/// 2. KWLocalDS.init() -> K-Whale 박스 오픈 + 스키마 버전 확인/초기화
/// 3. seedMeta(로컬) vs 번들 metadata 비교 -> ingest 필요 여부 판단
/// 4. 필요 시 ingestFromAssets() 전체 인제스트
/// 5. warmup()으로 첫 화면 체감속도 개선용 데이터 미리 로드
///
/// 일반 호출 예시 (부트스트랩 화면 등):
///
///   final usecase = ref.read(bootstrapUseCaseProviderOverrideSafe);
///   await usecase(); // 완료 후 홈 진입 등
///
/// ※ 중요:
/// BootstrapUseCase 자체는 동기 생성자지만,
/// 내부에서 call()은 async다.
/// call()은 UI progress 콜백(onStatus)도 받을 수 있다.
class BootstrapUseCase {
  final HiveService _hive;
  final AppConfig _config;
  final KWLocalDS _local;
  final KWIngestDS _ingest;

  BootstrapUseCase({
    required HiveService hive,
    required AppConfig config,
    required KWLocalDS local,
    required KWIngestDS ingest,
  })  : _hive = hive,
        _config = config,
        _local = local,
        _ingest = ingest;

  /// 실제 부트스트랩 실행 엔트리
  ///
  /// onStatus(stage, progress[0~1])로 단계별 진행률을 끊어서 전달 가능.
  ///
  /// 단계(stage) 예:
  ///   'open_boxes', 'check_version', 'ingest', 'warmup', 'done'
  Future<void> call({
    void Function(String stage, double progress)? onStatus,
  }) async {
    final startedAt = DateTime.now();

    void report(String stage, double progress) {
      // stage: 'open_boxes', 'check_version', 'ingest', 'warmup', 'done'
      if (onStatus != null) {
        onStatus(stage, progress.clamp(0.0, 1.0));
      }
      debugPrint(
        '[Bootstrap] $stage (${(progress * 100).toStringAsFixed(0)}%)',
      );
    }

    // 0. HiveService 상태 가드 (main 쪽에서 미리 init() 안 했으면 경고만)
    if (!_hiveInitialized()) {
      debugPrint(
        '[Bootstrap] WARNING: HiveService not initialized before bootstrap.',
      );
    }

    // 1. K-Whale 박스 오픈 + 스키마 버전 확인 (필요 시 clearAll)
    report('open_boxes', 0.05);
    await _local.init(); // openKWhaleBoxes() + schema version check 등

    // 2. 현재 로컬 데이터 vs 번들 비교
    report('check_version', 0.10);
    final needIngest = await _ingest.needsIngest();

    // 3. 필요하면 전체 인제스트
    if (needIngest) {
      debugPrint(
        '[Bootstrap] ingest required → running ingestFromAssets',
      );
      report('ingest', 0.20);

      final ingestReport = await _ingest.ingestFromAssets(
        onProgress: ({required int processed, required int total}) {
          // processed/total을 0.2~0.8 사이의 progress로 매핑해줌
          final frac = total == 0 ? 0.0 : processed / total;
          final scaled = 0.20 + frac * 0.60; // 20%~80%
          report('ingest', scaled);
        },
      );

      debugPrint('[Bootstrap] ingest done: $ingestReport');
    } else {
      debugPrint(
        '[Bootstrap] ingest not needed (already up to date)',
      );
    }

    // 4. warmup: 첫 화면에서 바로 쓸 핵심 데이터 한번 터치해
    //    cold read penalty 줄이기
    report('warmup', 0.90);
    await _warmup();

    // 5. 완료
    report('done', 1.0);

    final elapsed = DateTime.now().difference(startedAt);
    debugPrint(
      '[Bootstrap] ✅ completed in ${elapsed.inMilliseconds}ms',
    );
  }

  /// 간단한 warmup 루틴.
  ///
  /// 목적:
  /// - 앱 첫 화면(대시보드 등)에서 바로 쓸 것들을 미리 읽어
  ///   Hive cold read를 한 번 치워둔다.
  ///
  /// 실패는 무시한다(앱 죽이면 안 되니까).
  Future<void> _warmup() async {
    try {
      // 1) seedMeta 한 번 읽어보기
      final meta = await _local.getSeedMeta();
      debugPrint(
        '[Bootstrap] warmup meta.version: ${meta?.version ?? "null"}',
      );

      // 2) 대시보드 스냅샷 미리 터치
      final dash = _local.stats.get('latest');
      debugPrint(
        '[Bootstrap] warmup dashboard snapshot exists? ${dash != null}',
      );

      // 3) 상위 랭킹/탑 홀딩스 등 미리 로딩하고 싶으면
      //    _local.warmupTopData() / buildSearchIndexIfNeeded() 등에 위임할 수 있다.
      // await _local.warmupTopData();
      // await _local.buildSearchIndexIfNeeded();
    } catch (e) {
      debugPrint('[Bootstrap] warmup skipped due to error: $e');
    }
  }

  bool _hiveInitialized() {
    // HiveService 쪽이 이미 init() / openKWhaleBoxes()가 끝났는지
    // 대충이라도 감지하려고 kwOpened 같은 getter를 쓴다.
    //
    // 실제론 main()에서:
    //   final hive = HiveService();
    //   await hive.init();
    //   await hive.openKWhaleBoxes();
    //
    // 이런 식으로 먼저 준비해두는 게 "정석"이고,
    // 여기서 false 떠도 부트스트랩은 시도는 할 거다.
    try {
      return _hive.kwOpened;
    } catch (_) {
      return false;
    }
  }
}

/// ⚠ WARNING / 매우 중요 ⚠
///
/// 이 Provider는 "직접 watch해서 바로 쓰는 용도"가 아니다.
///
/// - bootstrapUseCaseProvider는 기본 구현이 `throw UnimplementedError`.
///   즉, override 안 하면 ref.watch(...) 시점에 바로 크래시 나도록
///   '일부러 그렇게' 만들어져 있다.
///
/// 왜 이렇게 했나?
/// - BootstrapUseCase를 만들려면 async 의존성(AppConfig, KWLocalDS, KWIngestDS 등)을
///   전부 resolve 해야 하는데, Provider (동기) 안에서는 `await`가 불가능.
/// - 그래서 앱의 실제 main() 또는 BootstrapPage에서 준비된 인스턴스로
///   overrideWithValue(...) 해서 써야 한다.
///
/// 사용 예(권장):
///
///   // main()에서:
///   final hive = HiveService();
///   await hive.init();
///   await hive.openKWhaleBoxes();
///
///   final cfg    = await AppConfig.initFromEnvironment();
///   final local  = KWLocalDS(hive); await local.init();
///   final ingest = KWIngestDS(local);
///
///   runApp(
///     ProviderScope(
///       overrides: [
///         bootstrapUseCaseProvider.overrideWithValue(
///           BootstrapUseCase(
///             hive: hive,
///             config: cfg,
///             local: local,
///             ingest: ingest,
///           ),
///         ),
///       ],
///       child: MyApp(),
///     ),
///   );
///
/// 그리고 나서 부트스트랩 화면에서:
///
///   final bootstrap = ref.read(bootstrapUseCaseProvider);
///   await bootstrap(); // 완료되면 홈으로 이동
///
/// 이 흐름을 안 지키면, ref.watch(bootstrapUseCaseProvider) 하는 순간
/// 아래 throw가 그대로 실행돼서 터진다.
/// 의도된 크래시다. override 안 하면 안 된다.
final bootstrapUseCaseProvider = Provider<BootstrapUseCase>((ref) {
  throw UnimplementedError(
    'bootstrapUseCaseProvider 의 기본 구현은 의도적으로 비어있습니다.\n'
    '→ 이 Provider는 반드시 ProviderScope.overrideWithValue(...) 로 실제 인스턴스를 주입해서 써야 합니다.\n'
    '→ override 없이 ref.watch()/ref.read() 하면 여기서 크래시 납니다 (의도된 방어 장치).',
  );
});


/// 참고: override 없이(테스트 등) 직접 조립하고 싶다면?
///
/// 부트스트랩 전용 화면에서 비동기 의존성들을 전부 resolve 한 다음,
/// 그 자리에서 BootstrapUseCase(...)를 new 해서 쓰면 된다. 예:
///
///   final hive   = ref.watch(kwHiveServiceProvider);
///   final cfg    = ref.watch(appConfigProvider).maybeWhen(
///                    data: (v) => v,
///                    orElse: () => null,
///                  );
///   final local  = ref.watch(kwLocalDsProvider).maybeWhen(
///                    data: (v) => v,
///                    orElse: () => null,
///                  );
///   final ingest = ref.watch(kwIngestProvider).maybeWhen(
///                    data: (v) => v,
///                    orElse: () => null,
///                  );
///
///   if (cfg != null && local != null && ingest != null) {
///     final usecase = BootstrapUseCase(
///       hive: hive,
///       config: cfg,
///       local: local,
///       ingest: ingest,
///     );
///     await usecase(); // 끝나면 홈으로 pushReplacement
///   }
///
/// 위 패턴은 splash/bootstrap 전용 페이지 안에서만 직접 써도 된다.
/// 일반 화면(shared provider)에서는 override 방식이 더 깔끔하다.
