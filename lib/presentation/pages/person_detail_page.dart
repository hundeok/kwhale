// lib/presentation/pages/person_detail_page.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart';
import '../../core/common/kw_types.dart'; // PersonSnapshotVM, FilingVM
import '../../domain/entities/asset.dart';
import '../../shared/theme/app_theme.dart';

/// 사람 상세 풀페이지
/// - 프로필 (PersonSnapshotVM)
/// - 자산 요약/그룹 (List<Asset> → 여기서 가공)
/// - 신고(공시) 타임라인 (List<FilingVM>)
class PersonDetailPage extends ConsumerWidget {
  const PersonDetailPage({super.key, required this.personId});

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapAsync = ref.watch(kwPersonSnapshotProvider(personId));
    final assetsAsync = ref.watch(kwPersonAssetsProvider(personId));
    final filingsAsync = ref.watch(kwPersonFilingsProvider(personId));

    // 셋 중 하나라도 로딩이면 로딩
    final isLoading =
        snapAsync.isLoading || assetsAsync.isLoading || filingsAsync.isLoading;

    // 셋 중 하나라도 에러면 에러 우선
    final Object? err =
        snapAsync.error ?? assetsAsync.error ?? filingsAsync.error;
    if (err != null) {
      return Scaffold(
        backgroundColor: AppTheme.navy900,
        appBar: _buildAppBar(context),
        body: _ErrorBox(message: err.toString()),
      );
    }

    if (isLoading) {
      return Scaffold(
        backgroundColor: AppTheme.navy900,
        appBar: _buildAppBar(context),
        body: const Center(
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppTheme.cyan400,
          ),
        ),
      );
    }

    // 여기까지 왔으면 셋 다 data
    final PersonSnapshotVM? person = snapAsync.value;
    final List<Asset> assets = assetsAsync.value ?? const <Asset>[];
    final Map<String, List<Asset>> grouped = _groupAssetsByCategory(assets);
    final List<FilingVM> filings = filingsAsync.value ?? const <FilingVM>[];

    return Scaffold(
      backgroundColor: AppTheme.navy900,
      appBar: _buildAppBar(context),
      body: CustomScrollView(
        slivers: [
          // 헤더
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: _PersonHeader(vm: person, personId: personId),
            ),
          ),
          // 자산 요약 바
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: _AssetSummaryBar(assets: assets),
            ),
          ),
          // 자산 그룹 타이틀
          if (assets.isNotEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: _SectionTitle(
                  icon: Icons.account_balance_wallet_rounded,
                  title: '보유 자산',
                ),
              ),
            ),
          // 자산 그룹 리스트
          if (assets.isNotEmpty)
            SliverList.builder(
              itemCount: grouped.length,
              itemBuilder: (context, index) {
                final key = grouped.keys.elementAt(index);
                final list = grouped[key]!;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: _AssetGroupCard(category: key, assets: list),
                );
              },
            ),
          // 신고 타임라인 타이틀
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: _SectionTitle(
                icon: Icons.history_rounded,
                title: '신고 타임라인',
                subtitle:
                    filings.isEmpty ? '신고 내역 없음' : '${filings.length}건',
              ),
            ),
          ),
          // 신고 타임라인
          if (filings.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 120),
                child: _EmptyBox(
                  message: '이 인물에 대한 신고(공시) 내역이 없습니다.',
                ),
              ),
            )
          else
            SliverList.builder(
              itemCount: filings.length,
              itemBuilder: (context, index) {
                final f = filings[index];
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: _FilingTimelineTile(filing: f),
                );
              },
            ),
          const SliverToBoxAdapter(
            child: SizedBox(height: 120),
          ),
        ],
      ),
    );
  }

  AppBar _buildAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: AppTheme.navy900,
      elevation: 0,
      titleSpacing: 0,
      leading: IconButton(
        icon: const Icon(
          Icons.arrow_back_ios_new_rounded,
          color: AppTheme.textOnDark,
          size: 18,
        ),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: const Text(
        '인물 상세',
        style: TextStyle(
          color: AppTheme.textOnDark,
          fontWeight: FontWeight.w600,
        ),
      ),
      actions: [
        IconButton(
          onPressed: () {
            // TODO: 즐겨찾기 / Pin / 메모 페이지로
          },
          icon: const Icon(Icons.star_border_rounded,
              color: AppTheme.textMuted),
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}

/// ─────────────────────────────────────────────
/// 1) 프로필 헤더
/// ─────────────────────────────────────────────
class _PersonHeader extends StatelessWidget {
  const _PersonHeader({required this.vm, required this.personId});

  final PersonSnapshotVM? vm;
  final String personId;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    final name = vm?.name ?? '미상 인물';
    final title = vm?.title;
    final org = vm?.org;
    final latest = vm?.latestDeclaredPeriod;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.navy700, width: 1),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 아바타
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.cyan600,
            ),
            child: Center(
              child: Text(
                name.isNotEmpty ? name.characters.first : '인',
                style: t.textTheme.titleMedium?.copyWith(
                  color: AppTheme.navy900,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          // 텍스트
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: t.textTheme.titleMedium?.copyWith(
                    color: AppTheme.textOnDark,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
                if (title != null && title.trim().isNotEmpty)
                  Text(
                    title,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                if (org != null && org.trim().isNotEmpty)
                  Text(
                    org,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted.withOpacity(0.9),
                    ),
                  ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.schedule_rounded,
                      size: 14,
                      color: AppTheme.textMuted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      latest != null ? '최근 신고: $latest' : '최근 신고 없음',
                      style: t.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // 액션
          IconButton(
            onPressed: () {
              // TODO: share / export
            },
            icon: const Icon(
              Icons.more_horiz_rounded,
              color: AppTheme.textMuted,
              size: 20,
            ),
          )
        ],
      ),
    );
  }
}

/// ─────────────────────────────────────────────
/// 2) 자산 요약 바
/// ─────────────────────────────────────────────
class _AssetSummaryBar extends StatelessWidget {
  const _AssetSummaryBar({required this.assets});

  final List<Asset> assets;

  @override
  Widget build(BuildContext context) {
    if (assets.isEmpty) {
      return Container(
        height: 80,
        decoration: BoxDecoration(
          color: AppTheme.navy800,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.navy700, width: 1),
        ),
        child: const Center(
          child: Text(
            '보유 자산 요약 없음',
            style: TextStyle(color: AppTheme.textMuted),
          ),
        ),
      );
    }

    // 카테고리별 합계
    final totals = <String, int>{};
    for (final a in assets) {
      final cat = _assetCategory(a);
      final current = totals[cat] ?? 0;
      totals[cat] = current + a.valuation;
    }

    // 상위 3개만
    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = entries.take(3).toList();

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.navy700, width: 1),
      ),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Row(
        children: [
          for (int i = 0; i < top.length; i++) ...[
            Expanded(
              child: _AssetSummaryPill(
                label: top[i].key,
                amountText: _formatKRW(top[i].value),
              ),
            ),
            if (i != top.length - 1)
              Container(
                width: 1,
                height: 36,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: AppTheme.navy700,
              ),
          ],
        ],
      ),
    );
  }
}

class _AssetSummaryPill extends StatelessWidget {
  const _AssetSummaryPill({required this.label, required this.amountText});

  final String label;
  final String amountText;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          overflow: TextOverflow.ellipsis,
          style: t.textTheme.bodySmall?.copyWith(
            color: AppTheme.textMuted,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          amountText,
          style: t.textTheme.bodyMedium?.copyWith(
            color: AppTheme.textOnDark,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// ─────────────────────────────────────────────
/// 3) 자산 그룹 카드
/// ─────────────────────────────────────────────
class _AssetGroupCard extends StatelessWidget {
  const _AssetGroupCard({
    required this.category,
    required this.assets,
  });

  final String category;
  final List<Asset> assets;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.navy700, width: 1),
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 헤더
          Row(
            children: [
              Icon(
                _iconForCategory(category),
                color: AppTheme.cyan400,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                category,
                style: t.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.textOnDark,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                '${assets.length}건',
                style: t.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < assets.length; i++) ...[
            _AssetRow(asset: assets[i]),
            if (i != assets.length - 1)
              Divider(
                height: 14,
                thickness: 1,
                color: AppTheme.navy700,
              ),
          ],
        ],
      ),
    );
  }

  IconData _iconForCategory(String cat) {
    switch (cat) {
      case 'realEstate':
      case 'building':
      case 'land':
        return Icons.house_rounded;
      case 'security':
      case 'stock':
        return Icons.trending_up_rounded;
      case 'deposit':
        return Icons.savings_rounded;
      case 'vehicle':
        return Icons.directions_car_filled_rounded;
      case 'digitalAsset':
      case 'crypto':
        return Icons.token_rounded;
      default:
        return Icons.folder_rounded;
    }
  }
}

class _AssetRow extends StatelessWidget {
  const _AssetRow({required this.asset});

  final Asset asset;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final name = _assetName(asset);
    final sub =
        asset.address?.trim().isNotEmpty == true ? asset.address!.trim() : null;
    final ownerLabel =
        asset.owner.trim().isNotEmpty ? asset.owner.trim() : null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 왼쪽 텍스트
        Expanded(
          child: RichText(
            text: TextSpan(
              style: t.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textOnDark,
                height: 1.3,
              ),
              children: [
                TextSpan(
                  text: '$name\n',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (sub != null)
                  TextSpan(
                    text: sub,
                    style: TextStyle(
                      color: AppTheme.textMuted,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                if (ownerLabel != null)
                  TextSpan(
                    text: ' · ${_ownerLabelKo(ownerLabel)}',
                    style: TextStyle(
                      color: AppTheme.cyan400,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        // 오른쪽 금액
        Text(
          _formatKRW(asset.valuation),
          style: t.textTheme.bodyMedium?.copyWith(
            color: AppTheme.textOnDark,
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.right,
        ),
      ],
    );
  }

  String _ownerLabelKo(String raw) {
    switch (raw) {
      case 'self':
        return '본인';
      case 'spouse':
        return '배우자';
      case 'child':
      case 'lineal':
        return '직계';
      default:
        return raw;
    }
  }
}

/// ─────────────────────────────────────────────
/// 4) 신고(공시) 타임라인 타일
/// ─────────────────────────────────────────────
class _FilingTimelineTile extends StatelessWidget {
  const _FilingTimelineTile({required this.filing});

  final FilingVM filing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    final periodText = filing.registeredDate != null
        ? _formatDateToPeriod(filing.registeredDate!)
        : (filing.type ?? '신고');

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.navy700, width: 1),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 타임라인 점
          Column(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: AppTheme.cyan400,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: 2,
                height: 42,
                color: AppTheme.navy700,
              ),
            ],
          ),
          const SizedBox(width: 10),
          // 내용
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  periodText,
                  style: t.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textOnDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (filing.title != null && filing.title!.trim().isNotEmpty)
                  Text(
                    filing.title!,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted,
                    ),
                  ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (filing.source != null &&
                        filing.source!.trim().isNotEmpty)
                      Text(
                        filing.source!,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: AppTheme.textMuted,
                        ),
                      ),
                    if (filing.url != null &&
                        filing.url!.trim().isNotEmpty) ...[
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.open_in_new_rounded,
                        size: 14,
                        color: AppTheme.textMuted,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            onPressed: () {
              // TODO: showKWFilingDetailSheet(filingId: filing.id)
            },
            icon: const Icon(
              Icons.open_in_new_rounded,
              color: AppTheme.textMuted,
              size: 18,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateToPeriod(DateTime dt) {
    final y = dt.toUtc().year.toString().padLeft(4, '0');
    final m = dt.toUtc().month.toString().padLeft(2, '0');
    return '$y-$m';
  }
}

/// ─────────────────────────────────────────────
/// 공통: 섹션 제목
/// ─────────────────────────────────────────────
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Row(
      children: [
        Icon(icon, color: AppTheme.textMuted, size: 18),
        const SizedBox(width: 6),
        Text(
          title,
          style: t.textTheme.bodyMedium?.copyWith(
            color: AppTheme.textOnDark,
            fontWeight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        if (subtitle != null && subtitle!.trim().isNotEmpty)
          Text(
            subtitle!,
            style: t.textTheme.bodySmall?.copyWith(
              color: AppTheme.textMuted,
            ),
          ),
      ],
    );
  }
}

/// ─────────────────────────────────────────────
/// 공통: 빈 박스
/// ─────────────────────────────────────────────
class _EmptyBox extends StatelessWidget {
  const _EmptyBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.navy700, width: 1),
      ),
      padding: const EdgeInsets.all(16),
      child: Text(
        message,
        style: t.textTheme.bodyMedium?.copyWith(
          color: AppTheme.textMuted,
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────
/// 공통: 에러 박스
/// ─────────────────────────────────────────────
class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Text(
          '로드 중 오류가 발생했어요.\n$message',
          textAlign: TextAlign.center,
          style: t.textTheme.bodyMedium?.copyWith(
            color: AppTheme.red,
          ),
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────
/// 헬퍼들
/// ─────────────────────────────────────────────

String _assetCategory(Asset a) {
  final c = a.category.trim();
  if (c.isNotEmpty) return c;
  final t = a.typeName.trim();
  if (t.isNotEmpty) return t;
  return '기타';
}

String _assetName(Asset a) {
  if (a.detail != null && a.detail!.trim().isNotEmpty) {
    return a.detail!.trim();
  }
  if (a.address != null && a.address!.trim().isNotEmpty) {
    return a.address!.trim();
  }
  if (a.typeName.trim().isNotEmpty) {
    return a.typeName.trim();
  }
  return '자산';
}

String _formatKRW(int v) {
  if (v >= 100000000) {
    final unit = (v / 100000000).toStringAsFixed(1);
    return '${unit}억';
  }
  if (v >= 10000) {
    final unit = (v / 10000).toStringAsFixed(0);
    return '${unit}만';
  }
  return '$v원';
}

Map<String, List<Asset>> _groupAssetsByCategory(List<Asset> assets) {
  final map = <String, List<Asset>>{};
  for (final a in assets) {
    final cat = _assetCategory(a);
    map.putIfAbsent(cat, () => <Asset>[]);
    map[cat]!.add(a);
  }
  return map;
}
