// lib/presentation/pages/insights_page.dart
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart';
import '../../core/common/kw_types.dart';
import '../../data/models/metrics_model.dart';
import '../../shared/theme/app_theme.dart';
import '../widgets/common_tile_widget.dart';

class InsightsPage extends ConsumerStatefulWidget {
  const InsightsPage({super.key});

  @override
  ConsumerState<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends ConsumerState<InsightsPage> {
  _HoldingsTab _tab = _HoldingsTab.stocks;

  @override
  Widget build(BuildContext context) {
    // ✅ 한 방에 다 가져옴 (대시보드 + stocks + crypto + estate)
    final asyncData = ref.watch(kwInsightsDataProvider);

    return Container(
      color: AppTheme.navy900,
      child: asyncData.when(
        loading: () => const _InsightsLoading(),
        error: (e, _) => _InsightsError(e.toString()),
        data: (data) {
          // 대시보드 → 프레젠테이션 번들로 변환
          final bundle = InsightsBundle.fromSnapshot(data.dash);

          // 탭에 따라 로컬에서만 골라씀 (watch 다시 안 함)
          final currentSection = switch (_tab) {
            _HoldingsTab.stocks => data.stocks,
            _HoldingsTab.crypto => data.crypto,
            _HoldingsTab.realEstate => data.estate,
          };

          return ListView(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.spacing16,
              AppTheme.spacing24,
              AppTheme.spacing16,
              120,
            ),
            children: [
              // ─── KPI ───
              GlassCarousel(
                height: 220,
                autoPlay: true,
                autoPlayInterval: const Duration(seconds: 4),
                items: [
                  _buildKpiCard(
                    icon: Icons.account_balance_wallet_outlined,
                    label: '순자산 총액',
                    value: bundle.kpi.totalNetWorth,
                    gradient: AppTheme.primaryGradient,
                    badge: 'TOTAL',
                  ),
                  _buildKpiCard(
                    icon: Icons.person_outline,
                    label: '1인 평균 순자산',
                    value: bundle.kpi.avgNetWorthPerPerson,
                    gradient: AppTheme.cyanGradient,
                    badge: 'AVG',
                  ),
                  _buildKpiCard(
                    icon: Icons.home_outlined,
                    label: '부동산 총액',
                    value: bundle.kpi.realEstateTotal,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppTheme.cyan500, AppTheme.cyan600],
                    ),
                    badge: 'ESTATE',
                  ),
                  _buildKpiCard(
                    icon: Icons.currency_bitcoin,
                    label: '디지털자산 총액',
                    value: bundle.kpi.cryptoTotal,
                    gradient: AppTheme.purpleGradient,
                    badge: 'CRYPTO',
                  ),
                ],
              ),

              const SizedBox(height: AppTheme.spacing24),

              // ─── DISTRIBUTION ───
              SectionGlassCard(
                title: 'ASSET DISTRIBUTION',
                child: SizedBox(
                  height: 140,
                  child: bundle.distribution.hasData
                      ? _buildDistributionChart(bundle.distribution.barHeights)
                      : const Center(
                          child: Text(
                            'No Data',
                            style: TextStyle(
                              color: AppTheme.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        ),
                ),
              ),

              const SizedBox(height: AppTheme.spacing16),

              // ─── TOP HOLDINGS ───
              SectionGlassCard(
                title: 'TOP HOLDINGS',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GlassButton(
                      label: 'Stocks',
                      onPressed: () => _changeTab(_HoldingsTab.stocks),
                      type: _tab == _HoldingsTab.stocks
                          ? GlassButtonType.primary
                          : GlassButtonType.secondary,
                      size: GlassButtonSize.small,
                    ),
                    const SizedBox(width: AppTheme.spacing8),
                    GlassButton(
                      label: 'Crypto',
                      onPressed: () => _changeTab(_HoldingsTab.crypto),
                      type: _tab == _HoldingsTab.crypto
                          ? GlassButtonType.primary
                          : GlassButtonType.secondary,
                      size: GlassButtonSize.small,
                    ),
                    const SizedBox(width: AppTheme.spacing8),
                    GlassButton(
                      label: 'Estate',
                      onPressed: () => _changeTab(_HoldingsTab.realEstate),
                      type: _tab == _HoldingsTab.realEstate
                          ? GlassButtonType.primary
                          : GlassButtonType.secondary,
                      size: GlassButtonSize.small,
                    ),
                  ],
                ),
                child: _buildHoldingsSection(currentSection),
              ),
            ],
          );
        },
      ),
    );
  }

  void _changeTab(_HoldingsTab tab) {
    if (_tab == tab) return;
    setState(() {
      _tab = tab;
    });
  }

  // ─────────────────────────────
  // sub-widgets
  // ─────────────────────────────

  Widget _buildHoldingsSection(TopHoldingsSectionVM sectionVm) {
    final presenter = TopHoldingsPresenter.fromVM(sectionVm);
    final rows = presenter.rows;
    if (rows.isEmpty) {
      return const SizedBox(
        height: 100,
        child: Center(
          child: Text(
            'No Holdings Data',
            style: TextStyle(
              color: AppTheme.textMuted,
              fontSize: 13,
            ),
          ),
        ),
      );
    }

    final showCount = math.min(rows.length, 15);
    return Column(
      children: [
        for (int i = 0; i < showCount; i++) ...[
          _buildHoldingRow(rows[i]),
          if (i != showCount - 1)
            const Divider(
              height: 1,
              thickness: 1,
              color: AppTheme.borderSubtle,
            ),
        ],
      ],
    );
  }

  Widget _buildKpiCard({
    required IconData icon,
    required String label,
    required String value,
    required Gradient gradient,
    required String badge,
  }) {
    return GlassCard(
      size: GlassCardSize.xl,
      style: GlassCardStyle.gradient,
      gradient: gradient,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              GlassCard(
                size: GlassCardSize.xs,
                opacity: 0.3,
                padding: const EdgeInsets.all(AppTheme.spacing8),
                child: Icon(
                  icon,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const Spacer(),
              GlassBadge(
                label: badge,
                color: Colors.white.withValues(alpha: 0.9),
                icon: Icons.trending_up,
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.white70,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: AppTheme.spacing8),
              Text(
                value.isEmpty ? '-' : value,
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: -0.8,
                  height: 1.0,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDistributionChart(List<int> values) {
    if (values.isEmpty) {
      return const Center(
        child: Text(
          'No Data',
          style: TextStyle(color: AppTheme.textMuted),
        ),
      );
    }
    final maxV = values.reduce(math.max);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (int i = 0; i < values.length; i++) ...[
          Expanded(
            child: GlassCard(
              size: GlassCardSize.xs,
              height: (values[i] / maxV) * 110 + 24,
              style: GlassCardStyle.gradient,
              gradient: const LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  AppTheme.cyan600,
                  AppTheme.purple500,
                ],
              ),
              padding: EdgeInsets.zero,
              child: const SizedBox(),
            ),
          ),
          if (i != values.length - 1) const SizedBox(width: 6),
        ],
      ],
    );
  }

  Widget _buildHoldingRow(TopHoldingRowPresenter row) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: AppTheme.spacing12,
        horizontal: AppTheme.spacing4,
      ),
      child: Row(
        children: [
          // 랭크
          GlassCard(
            size: GlassCardSize.xs,
            width: 32,
            height: 32,
            style:
                row.highlight ? GlassCardStyle.gradient : GlassCardStyle.flat,
            gradient: row.highlight ? AppTheme.primaryGradient : null,
            opacity: row.highlight ? 1.0 : 0.3,
            padding: EdgeInsets.zero,
            child: Center(
              child: Text(
                '${row.rank}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: row.highlight ? Colors.white : AppTheme.textMuted,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppTheme.spacing12),
          // 이름 + 보유자수
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: row.highlight
                        ? AppTheme.cyan600
                        : AppTheme.textOnDark,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  row.holdersText,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          GlassBadge(
            label: row.totalValText,
            color: row.highlight ? AppTheme.cyan600 : AppTheme.textMuted,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────
// 상태별 위젯
// ─────────────────────────────

class _InsightsLoading extends StatelessWidget {
  const _InsightsLoading();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        SizedBox(
          height: 220,
          child: GlassCard(
            size: GlassCardSize.xl,
            style: GlassCardStyle.gradient,
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppTheme.cyan600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _InsightsError extends StatelessWidget {
  const _InsightsError(this.msg);
  final String msg;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'Error: $msg',
        style: const TextStyle(color: AppTheme.red),
      ),
    );
  }
}

// UI 탭
enum _HoldingsTab {
  stocks,
  crypto,
  realEstate,
}
