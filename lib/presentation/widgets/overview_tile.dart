// lib/presentation/widgets/overview_tile.dart
//
// Overview 페이지 전용 UI 묶음
// - 페이지는 데이터만 넘기고 여기서는 보여주기만 한다.
// - Riverpod / sheet import 절대 안 한다.
// - 콜백으로만 액션 노출: onOpenFilter, onOpenPerson
// - 추가: onOpenAllPersons / onOpenAllAssets / onOpenAllFilings
// - 추가2: onOpenStocks / onOpenCrypto / onOpenRealEstate (자산군 카드 전용)

import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../shared/theme/app_theme.dart';
import '../../data/models/metrics_model.dart';

class OverviewDashboardSection extends StatelessWidget {
  const OverviewDashboardSection({
    super.key,
    required this.bundle,
    this.onOpenFilter,
    this.onOpenPerson,
    this.onOpenAllPersons,
    this.onOpenAllAssets,
    this.onOpenAllFilings,
    this.onOpenStocks,
    this.onOpenCrypto,
    this.onOpenRealEstate,
  });

  final OverviewPresentationBundle bundle;
  final VoidCallback? onOpenFilter;
  final void Function(String personId)? onOpenPerson;

  // 더보기
  final VoidCallback? onOpenAllPersons;
  final VoidCallback? onOpenAllAssets;
  final VoidCallback? onOpenAllFilings;

  // 자산군 전용
  final VoidCallback? onOpenStocks;
  final VoidCallback? onOpenCrypto;
  final VoidCallback? onOpenRealEstate;

  @override
  Widget build(BuildContext context) {
    final metrics = bundle.metrics;
    final compItems = bundle.compositionRows;
    final rankingItems = bundle.rankingRows;
    final vehicle = bundle.vehicleStats;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _MetricsGrid(
          metrics: metrics,
          onOpenFilter: onOpenFilter,
          onOpenStocks: onOpenStocks,
          onOpenCrypto: onOpenCrypto,
          onOpenRealEstate: onOpenRealEstate,
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: '자산 구성 비율',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                onPressed: onOpenFilter,
                icon: const Icon(
                  Icons.tune_rounded,
                  color: AppTheme.textMuted,
                  size: 18,
                ),
                splashRadius: 20,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              ),
              IconButton(
                onPressed: onOpenAllAssets,
                icon: const Icon(
                  Icons.chevron_right,
                  color: AppTheme.textMuted,
                  size: 18,
                ),
                splashRadius: 20,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              ),
            ],
          ),
          child: _AllocationBreakdown(comp: compItems),
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: '자산별 최대 보유자',
          trailing: IconButton(
            onPressed: onOpenAllPersons,
            icon: const Icon(
              Icons.chevron_right,
              color: AppTheme.textMuted,
              size: 18,
            ),
          ),
          child: _TopRankingList(
            items: rankingItems,
            onTapPerson: onOpenPerson,
          ),
        ),
        const SizedBox(height: 16),
        if (vehicle != null)
          _VehicleStatsCard(
            p: vehicle,
          ),
        if (onOpenAllFilings != null) ...[
          const SizedBox(height: 16),
          _SectionCard(
            title: '신고서 아카이브',
            trailing: IconButton(
              onPressed: onOpenAllFilings,
              icon: const Icon(
                Icons.chevron_right,
                color: AppTheme.textMuted,
                size: 18,
              ),
            ),
            child: const Text(
              '연도별 신고서 전체 보기',
              style: TextStyle(color: AppTheme.textMuted),
            ),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────
// Metrics
// ─────────────────────────────────────────────
class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({
    required this.metrics,
    this.onOpenFilter,
    this.onOpenStocks,
    this.onOpenCrypto,
    this.onOpenRealEstate,
  });

  final OverviewMetricsModel metrics;
  final VoidCallback? onOpenFilter;
  final VoidCallback? onOpenStocks;
  final VoidCallback? onOpenCrypto;
  final VoidCallback? onOpenRealEstate;

  void _openTypedFilter(BuildContext context, {String? assetType}) {
    if (onOpenFilter == null) return;
    onOpenFilter!.call();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, c) {
        final isNarrow = c.maxWidth < 360;

        final cards = <Widget>[
          _MetricCard(
            header: '순자산 총액',
            main: metrics.netWorthText,
            onTap: onOpenFilter,
          ),
          _MetricCard(
            header: '1인 평균 순자산',
            main: metrics.avgNetWorthText,
            onTap: onOpenFilter,
          ),
          _MetricCard(
            header: '인원 수',
            main: metrics.participantsText,
            footer: '명',
            onTap: onOpenFilter,
          ),
          _MetricCard(
            header: '부동산',
            main: metrics.realEstateText,
            // 부동산 카드 → 우선 전용 콜백, 없으면 필터
            onTap: onOpenRealEstate ??
                () => _openTypedFilter(context, assetType: 'real_estate'),
          ),
          _MetricCard(
            header: '증권',
            main: metrics.securitiesText,
            // 증권 카드 → 전용 콜백, 없으면 필터
            onTap: onOpenStocks ??
                () => _openTypedFilter(context, assetType: 'securities'),
          ),
          _MetricCard(
            header: '디지털자산',
            main: metrics.cryptoText,
            // 디지털자산 카드 → 전용 콜백, 없으면 필터
            onTap: onOpenCrypto ??
                () => _openTypedFilter(context, assetType: 'crypto'),
          ),
          _MetricCard(
            header: '기타',
            main: metrics.otherText,
            onTap: () => _openTypedFilter(context, assetType: 'other'),
          ),
        ];

        if (isNarrow) {
          return Column(
            children: [
              for (int i = 0; i < cards.length; i++) ...[
                cards[i],
                if (i != cards.length - 1) const SizedBox(height: 12),
              ],
            ],
          );
        }

        final rows = <Row>[];
        for (int i = 0; i < cards.length; i += 2) {
          rows.add(
            Row(
              children: [
                Expanded(child: cards[i]),
                const SizedBox(width: 12),
                if (i + 1 < cards.length)
                  Expanded(child: cards[i + 1])
                else
                  const Expanded(child: SizedBox.shrink()),
              ],
            ),
          );
        }

        return Column(
          children: [
            for (int r = 0; r < rows.length; r++) ...[
              rows[r],
              if (r != rows.length - 1) const SizedBox(height: 12),
            ],
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.header,
    required this.main,
    this.footer,
    this.onTap,
  });

  final String header;
  final String main;
  final String? footer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    final body = Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.navy700, width: 1),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            header,
            style: t.textTheme.bodySmall?.copyWith(
              color: AppTheme.textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            main.isEmpty ? '-' : main,
            style: t.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: AppTheme.textOnDark,
              height: 1.1,
            ),
          ),
          if (footer != null && footer!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              footer!,
              style: t.textTheme.bodySmall?.copyWith(
                color: AppTheme.textMuted,
                fontWeight: FontWeight.w500,
                height: 1.2,
              ),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return body;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: body,
    );
  }
}

// ─────────────────────────────────────────────
// Allocation
// ─────────────────────────────────────────────
class _AllocationBreakdown extends StatelessWidget {
  const _AllocationBreakdown({required this.comp});
  final List<AssetCompositionRowModel> comp;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final firstPct = comp.isNotEmpty ? comp.first.pctText : '-';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 96,
          height: 96,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(
              colors: [
                AppTheme.cyan500,
                AppTheme.cyan700,
                AppTheme.navy600,
                AppTheme.cyan500,
              ],
            ),
          ),
          child: Center(
            child: Text(
              firstPct,
              style: t.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textOnDark,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            children: [
              for (int i = 0; i < comp.length; i++) ...[
                _AllocationRow(item: comp[i]),
                if (i != comp.length - 1)
                  const Divider(
                    color: AppTheme.navy700,
                    height: 12,
                    thickness: 1,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _AllocationRow extends StatelessWidget {
  const _AllocationRow({required this.item});
  final AssetCompositionRowModel item;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: RichText(
            text: TextSpan(
              style: t.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textOnDark,
                height: 1.3,
              ),
              children: [
                TextSpan(
                  text: '${item.label}\n',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                TextSpan(
                  text: item.pctText,
                  style: const TextStyle(
                    color: AppTheme.textMuted,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          item.amountText,
          textAlign: TextAlign.right,
          style: t.textTheme.bodyMedium?.copyWith(
            color: AppTheme.textOnDark,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
// Top ranking
// ─────────────────────────────────────────────
class _TopRankingList extends StatelessWidget {
  const _TopRankingList({
    required this.items,
    this.onTapPerson,
  });

  final List<TopRankingRowModel> items;
  final void Function(String personId)? onTapPerson;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    if (items.isEmpty) {
      return Text(
        '데이터 없음',
        style: t.textTheme.bodySmall?.copyWith(color: AppTheme.textMuted),
      );
    }

    return Column(
      children: [
        for (int i = 0; i < items.length; i++) ...[
          _RankingRow(
            item: items[i],
            onTapPerson: onTapPerson,
          ),
          if (i != items.length - 1)
            const Divider(
              color: AppTheme.navy700,
              height: 12,
              thickness: 1,
            ),
        ],
      ],
    );
  }
}

class _RankingRow extends StatelessWidget {
  const _RankingRow({
    required this.item,
    this.onTapPerson,
  });

  final TopRankingRowModel item;
  final void Function(String personId)? onTapPerson;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    final headline = item.category.isEmpty
        ? '${item.holder}\n'
        : '${item.category} · ${item.holder}\n';

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        final personId = item.personId ?? item.holderId;
        if (personId == null || personId.isEmpty) return;
        if (onTapPerson != null) {
          onTapPerson!(personId);
        }
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: RichText(
              text: TextSpan(
                style: t.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.textOnDark,
                  height: 1.3,
                ),
                children: [
                  TextSpan(
                    text: headline,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (item.extra.trim().isNotEmpty)
                    TextSpan(
                      text: item.extra,
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            item.amountText,
            textAlign: TextAlign.right,
            style: t.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textOnDark,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Vehicle
// ─────────────────────────────────────────────
class _VehicleStatsCard extends StatelessWidget {
  const _VehicleStatsCard({required this.p});

  final VehicleStatsPresenter p;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return _SectionCard(
      title: '차량 보유 현황',
      trailing: const Icon(
        Icons.directions_car_filled_rounded,
        color: AppTheme.textMuted,
        size: 18,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _VehicleRow(label: '총 차량 수', value: p.totalVehiclesText),
          _VehicleRow(label: '보유자 수', value: p.totalOwnersText),
          _VehicleRow(
            label: '1인당 평균 보유',
            value: p.avgVehiclesPerOwnerText,
            suffix: '대',
          ),
          _VehicleRow(label: '평균 차량 가치', value: p.avgCarValueText),
          const SizedBox(height: 12),
          Text(
            '최다 보유자',
            style: t.textTheme.bodySmall?.copyWith(
              color: AppTheme.textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          _VehicleRow(
            label: p.maxHolderName,
            value: p.maxHolderCountText,
            sub: p.maxHolderOrgTitle,
          ),
          const SizedBox(height: 12),
          Text(
            '가장 비싼 차량',
            style: t.textTheme.bodySmall?.copyWith(
              color: AppTheme.textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          _VehicleRow(
            label: p.mostExpensiveOwnerName,
            value: p.mostExpensiveCarValue,
            sub: p.mostExpensiveCarDesc,
          ),
        ],
      ),
    );
  }
}

class _VehicleRow extends StatelessWidget {
  const _VehicleRow({
    required this.label,
    required this.value,
    this.sub,
    this.suffix,
  });

  final String label;
  final String value;
  final String? sub;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final display = suffix == null ? value : '$value $suffix';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: RichText(
              text: TextSpan(
                style: t.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.textOnDark,
                  height: 1.3,
                ),
                children: [
                  TextSpan(
                    text: '$label\n',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (sub != null && sub!.trim().isNotEmpty)
                    TextSpan(
                      text: sub,
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            display,
            textAlign: TextAlign.right,
            style: t.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textOnDark,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Common cards
// ─────────────────────────────────────────────
class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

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
        boxShadow: const [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 16,
            spreadRadius: -8,
            offset: Offset(0, 10),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title.trim().isNotEmpty || trailing != null) ...[
            Row(
              children: [
                if (title.trim().isNotEmpty)
                  Text(
                    title,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                const Spacer(),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}

class OverviewErrorCard extends StatelessWidget {
  const OverviewErrorCard({
    super.key,
    required this.title,
    required this.message,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.red.withOpacity(0.4),
          width: 1,
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: AppTheme.red,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$title\n$message',
              style: t.textTheme.bodySmall?.copyWith(
                color: AppTheme.red,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// (옵션) 아주 가벼운 막대 스파크라인
// ─────────────────────────────────────────────
class OverviewBarSparkline extends StatelessWidget {
  const OverviewBarSparkline({super.key, required this.values});
  final List<int> values;

  @override
  Widget build(BuildContext context) {
    final maxV = values.isEmpty ? 1 : values.reduce(math.max);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (int i = 0; i < values.length; i++) ...[
          Expanded(
            child: Container(
              height: (values[i] / maxV) * 60 + 8,
              decoration: BoxDecoration(
                color: AppTheme.cyan500,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          if (i != values.length - 1) const SizedBox(width: 4),
        ],
      ],
    );
  }
}
