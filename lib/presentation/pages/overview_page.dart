// lib/presentation/pages/overview_page.dart
//
// 역할 최소화 + 프로바이더만 보는 정석 버전
// - 데이터: kwDashboardProvider 한 군데만 watch
// - 위젯: overview_tile.dart (UI-only)
// - 액션: 여기서만 시트/퀵시트/더보기 네비 호출

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart';
import '../../core/utils/logger.dart';
import '../../shared/theme/app_theme.dart';

import '../../data/models/metrics_model.dart';
import '../widgets/overview_tile.dart';

// 시트들
import '../sheets/filter_sheet.dart';
import '../sheets/person_quick_sheet.dart';

// 페이지들 (더보기용)
import 'asset_list_page.dart';
import 'filing_archive_page.dart';
import 'person_list_page.dart';

// 자산군 전용 페이지들
import 'stock_assets_page.dart';          // 증권 전용 (아까 만든 거)
import 'asset_category_page.dart';        // 범용 카테고리 페이지 (디지털자산, 부동산 등)

class OverviewPage extends ConsumerStatefulWidget {
  const OverviewPage({super.key});

  @override
  ConsumerState<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends ConsumerState<OverviewPage> {
  bool _showDev = false;

  @override
  Widget build(BuildContext context) {
    final dashSnap = ref.watch(kwDashboardProvider);
    final t = Theme.of(context);

    return Container(
      color: t.scaffoldBackgroundColor,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 120),
        children: [
          // 헤더
          dashSnap.when(
            data: (vm) {
              final bundle = OverviewPresentationBundle.fromSnapshot(vm);
              return _HeaderBar(info: bundle.header);
            },
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 20),

          // 본문
          dashSnap.when(
            data: (vm) {
              final bundle = OverviewPresentationBundle.fromSnapshot(vm);

              assert(() {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  log.i('=== DASHBOARD SNAPSHOT ===');
                  log.i('totalPersons    -> ${vm.totalPersons}');
                  log.i('exportDate      -> ${vm.exportDate}');
                  log.i('overviewCards   -> ${vm.overviewCards.length}');
                  log.i('averagesCards   -> ${vm.averagesCards.length}');
                  log.i('assetComposition-> ${vm.assetComposition.length}');
                  log.i('topAssetRankings-> ${vm.topAssetRankings.length}');
                });
                return true;
              }());

              return OverviewDashboardSection(
                bundle: bundle,

                // 공통 필터
                onOpenFilter: () => _openFilter(context),

                // 사람 탭 → 퀵시트
                onOpenPerson: (personId) =>
                    _openPersonQuick(context, personId: personId),

                // ===== 더보기들 =====
                onOpenAllPersons: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const PersonListPage(),
                    ),
                  );
                },
                onOpenAllAssets: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AssetListPage(),
                    ),
                  );
                },
                onOpenAllFilings: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const FilingArchivePage(),
                    ),
                  );
                },

                // ===== 자산군 바로가기들 =====
                // overview_tile.dart 에서
                //  - '증권' 카드 → onOpenStocks()
                //  - '디지털자산' 카드 → onOpenCrypto()
                //  - '부동산' 카드 → onOpenRealEstate()
                onOpenStocks: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const StockAssetsPage(),
                    ),
                  );
                },
                onOpenCrypto: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AssetCategoryPage(
                        category: 'digitalAsset',
                        title: '디지털자산',
                      ),
                    ),
                  );
                },
                onOpenRealEstate: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AssetCategoryPage(
                        category: 'realEstate',
                        title: '부동산',
                      ),
                    ),
                  );
                },
              );
            },
            loading: () => const _LoadingSection(),
            error: (e, st) => OverviewErrorCard(
              title: 'Dashboard Error',
              message: e.toString(),
            ),
          ),
          const SizedBox(height: 24),

          // Dev ingest
          _DevToggle(
            show: _showDev,
            onToggle: () => setState(() => _showDev = !_showDev),
          ),
          if (_showDev) const SizedBox(height: 12),
          if (_showDev) const _DevIngestSection(),
        ],
      ),
    );
  }

  Future<void> _openFilter(BuildContext context) async {
    await showFilterSheet(
      context,
      initial: const FilterSheetResult(),
      onApply: (res) {
        log.i('[Overview] filter applied: '
            '${res.assetType} / ${res.year} / ${res.owner} / ${res.region}');
      },
    );
  }

  void _openPersonQuick(BuildContext context, {required String personId}) {
    showPersonQuickSheet(
      context,
      personId: personId,
      onViewFull: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const PersonListPage(),
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────
// Header
// ─────────────────────────────────────────────
class _HeaderBar extends StatelessWidget {
  const _HeaderBar({required this.info});
  final HeaderInfo info;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          info.titleText,
          style: t.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w600,
            color: AppTheme.textOnDark,
            height: 1.1,
          ),
        ),
        const SizedBox(width: 8),
        if (info.dateLabelText.isNotEmpty)
          Text(
            info.dateLabelText,
            style: t.textTheme.bodySmall?.copyWith(
              color: AppTheme.textMuted,
              fontWeight: FontWeight.w400,
              height: 1.4,
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
// Loading
// ─────────────────────────────────────────────
class _LoadingSection extends StatelessWidget {
  const _LoadingSection();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.navy700,
          width: 1,
        ),
      ),
      padding: const EdgeInsets.all(24),
      child: const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: AppTheme.cyan400,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Dev ingest section (기존 그대로)
// ─────────────────────────────────────────────
class _DevIngestSection extends ConsumerStatefulWidget {
  const _DevIngestSection();

  @override
  ConsumerState<_DevIngestSection> createState() =>
      _DevIngestSectionState();
}

class _DevIngestSectionState extends ConsumerState<_DevIngestSection> {
  double _progress = 0;
  String _status = 'idle';

  Future<void> _runIngest() async {
    if (_status == 'loading') return;

    setState(() {
      _progress = 0;
      _status = 'loading';
    });

    try {
      final ingest = await ref.read(kwIngestProvider.future);
      final report = await ingest.ingestFromAssets(
        batchSize: 8000,
        onProgress: ({required int processed, required int total}) {
          final frac = total == 0 ? 0.0 : processed / total;
          if (!mounted) return;
          setState(() {
            _progress = frac.clamp(0.0, 1.0);
          });
        },
      );

      log.i('[INGEST] $report');

      if (!mounted) return;
      setState(() => _status = 'done');

      // 대시보드 다시 땡김
      ref.invalidate(kwDashboardProvider);
    } catch (e, st) {
      log.e('[INGEST] failed', e, st);
      if (!mounted) return;
      setState(() => _status = 'error');
    }
  }

  String _pctText() {
    if (_status == 'loading') {
      final v100 = _progress * 100.0;
      final scaled = (v100 * 10).roundToDouble() / 10.0;
      return '${scaled.toStringAsFixed(1)}%';
    }
    if (_status == 'done') return '100%';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.navy700,
          width: 1,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Developer / Data Sync',
                style: t.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              const Icon(
                Icons.tune_rounded,
                color: AppTheme.textMuted,
                size: 18,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'assets/kwhale_data.json → Hive ingest',
            style: t.textTheme.bodySmall?.copyWith(
              color: AppTheme.textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            minHeight: 6,
            value: _status == 'loading'
                ? _progress
                : (_status == 'done' ? 1.0 : null),
            color: AppTheme.cyan400,
            backgroundColor: AppTheme.navy700,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.navy700,
                  foregroundColor: AppTheme.textOnDark,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  textStyle: t.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: _status == 'loading' ? null : _runIngest,
                icon: const Icon(Icons.download),
                label: const Text('Run ingest'),
              ),
              const SizedBox(width: 12),
              Text(
                'status: $_status ${_pctText()}',
                style: t.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textMuted,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DevToggle extends StatelessWidget {
  const _DevToggle({
    required this.show,
    required this.onToggle,
  });

  final bool show;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return GestureDetector(
      onTap: onToggle,
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          Text(
            'Developer / Data Tools',
            style: t.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            show ? Icons.expand_less : Icons.expand_more,
            color: AppTheme.textMuted,
            size: 18,
          ),
        ],
      ),
    );
  }
}
