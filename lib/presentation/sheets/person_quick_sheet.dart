// lib/presentation/sheets/person_quick_sheet.dart
//
// PersonQuickSheet
// - 지도 핀 / 검색 결과에서 사람 탭했을 때 띄우는 미니 시트
// - 사람 기본 정보 + 대표 자산 몇 개 + 최근 신고서 몇 개
// - "전체 보기" 누르면 PersonDetailPage 로 넘기면 됨 (onViewFull 콜백)
// - 사용하는 provider (이미 DI 에 있음):
//   ref.watch(kwPersonSnapshotProvider(personId));
//   ref.watch(kwPersonAssetsProvider(personId));
//   ref.watch(kwPersonFilingsProvider(personId));
//
// - 테마: K-Whale navy/cyan

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart';
import '../../core/common/kw_types.dart';
import '../../domain/entities/asset.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/utils/amount_formatter.dart';

/// 헬퍼: 어디서든 호출해서 시트 띄우기
Future<void> showPersonQuickSheet(
  BuildContext context, {
  required String personId,
  VoidCallback? onViewFull,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    // ✅ 여기서는 기존 ProviderScope를 그대로 쓴다. (새로 안 감쌈)
    builder: (_) => PersonQuickSheet(
      personId: personId,
      onViewFull: onViewFull,
    ),
  );
}

class PersonQuickSheet extends ConsumerWidget {
  const PersonQuickSheet({
    super.key,
    required this.personId,
    this.onViewFull,
  });

  final String personId;
  final VoidCallback? onViewFull;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapAsync = ref.watch(kwPersonSnapshotProvider(personId));
    final assetsAsync = ref.watch(kwPersonAssetsProvider(personId));
    final filingsAsync = ref.watch(kwPersonFilingsProvider(personId));

    return DraggableScrollableSheet(
      initialChildSize: 0.36,
      minChildSize: 0.32,
      maxChildSize: 0.9,
      builder: (context, scrollCtrl) {
        return Container(
          decoration: const BoxDecoration(
            color: AppTheme.navy900,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.navy700,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: [
                    // 헤더
                    snapAsync.when(
                      loading: () => const _HeaderLoading(),
                      error: (e, st) => _HeaderError(message: e.toString()),
                      data: (vm) => _Header(
                        vm: vm,
                        onViewFull: onViewFull,
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 자산 섹션
                    Text(
                      '대표 자산',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppTheme.textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                    const SizedBox(height: 6),
                    assetsAsync.when(
                      loading: () => const _SmallLoading(),
                      error: (e, st) => _SmallError(msg: e.toString()),
                      data: (list) {
                        if (list.isEmpty) {
                          return const _SmallEmpty(label: '등록된 자산이 없습니다.');
                        }
                        final top = list.take(3).toList();
                        return Column(
                          children: [
                            for (final a in top) _AssetRow(asset: a),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 14),

                    // 신고서 섹션
                    Text(
                      '신고서',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppTheme.textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                    const SizedBox(height: 6),
                    filingsAsync.when(
                      loading: () => const _SmallLoading(),
                      error: (e, st) => _SmallError(msg: e.toString()),
                      data: (list) {
                        if (list.isEmpty) {
                          return const _SmallEmpty(label: '신고 이력이 없습니다.');
                        }
                        final top = list.take(2).toList();
                        return Column(
                          children: [
                            for (final f in top) _FilingRow(vm: f),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────
// Header
// ─────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({
    required this.vm,
    this.onViewFull,
  });

  final PersonSnapshotVM? vm;
  final VoidCallback? onViewFull;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    final name = vm?.name ?? '이름 없음';
    final title = vm?.title ?? '';
    final org = vm?.org ?? '';
    final region = vm?.regionHint ?? '';
    final latest = vm?.latestDeclaredPeriod ?? '';
    final assetCount = vm?.assetCount ?? 0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 아바타
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppTheme.cyan500.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppTheme.cyan400.withValues(alpha: 0.6),
              width: 1,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            name.isNotEmpty ? name.characters.first : '?',
            style: t.textTheme.titleMedium?.copyWith(
                  color: AppTheme.textOnDark,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
        const SizedBox(width: 12),
        // 정보 + 전체보기
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 이름 + 전체보기 버튼
              Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: t.textTheme.titleMedium?.copyWith(
                            color: AppTheme.textOnDark,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                  TextButton(
                    onPressed: onViewFull == null
                        ? null
                        : () {
                            // 1) 시트 닫고
                            Navigator.of(context).pop();
                            // 2) 다음 프레임에 push → 레이스 방지
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              onViewFull!();
                            });
                          },
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 0),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      '전체 보기',
                      style: TextStyle(
                        color: AppTheme.cyan400,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              if (title.isNotEmpty)
                Text(
                  title,
                  style: t.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textMuted.withValues(alpha: 0.95),
                      ),
                ),
              if (org.isNotEmpty)
                Text(
                  org,
                  style: t.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textMuted,
                      ),
                ),
              if (region.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  region,
                  style: t.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textMuted,
                      ),
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    '자산 $assetCount건',
                    style: t.textTheme.bodySmall?.copyWith(
                          color: AppTheme.textMuted,
                        ),
                  ),
                  if (latest.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(
                      '최근 신고 $latest',
                      style: t.textTheme.bodySmall?.copyWith(
                            color: AppTheme.textMuted,
                          ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeaderLoading extends StatelessWidget {
  const _HeaderLoading();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppTheme.navy800,
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            children: [
              Container(
                height: 14,
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  color: AppTheme.navy800,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              Container(
                height: 12,
                decoration: BoxDecoration(
                  color: AppTheme.navy800,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeaderError extends StatelessWidget {
  const _HeaderError({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Text(
      '로딩 실패: $message',
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppTheme.red,
          ),
    );
  }
}

// ─────────────────────────────────────────────
// 자산 row
// ─────────────────────────────────────────────

class _AssetRow extends StatelessWidget {
  const _AssetRow({required this.asset});
  final Asset asset;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    final title = asset.detail?.trim().isNotEmpty == true
        ? asset.detail!.trim()
        : (asset.address?.trim().isNotEmpty == true
            ? asset.address!.trim()
            : '자산');

    final kind = asset.category.trim().isNotEmpty
        ? asset.category
        : asset.typeName.trim();

    final amount = asset.valuation;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.navy700, width: 1),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: AppTheme.cyan500.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.pie_chart_outline_rounded,
              size: 16,
              color: AppTheme.cyan400,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: t.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.textOnDark,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (kind.isNotEmpty)
                  Text(
                    kind,
                    style: t.textTheme.bodySmall?.copyWith(
                          color: AppTheme.textMuted,
                        ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (amount > 0)
            Text(
              AmountFormatter.formatWonCompact(amount),
              style: t.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textOnDark,
                    fontWeight: FontWeight.w600,
                  ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// 신고서 row
// ─────────────────────────────────────────────

class _FilingRow extends StatelessWidget {
  const _FilingRow({required this.vm});
  final FilingVM vm;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final title = vm.title ?? vm.formName ?? '신고서';
    final y = (vm.year ?? vm.reportYear)?.toString() ?? '';
    final submitted = vm.submittedAt ?? vm.createdAt ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.navy700, width: 1),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.description_outlined,
            size: 18,
            color: AppTheme.cyan400,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: t.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.textOnDark,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  [if (y.isNotEmpty) y, if (submitted.isNotEmpty) submitted]
                      .join(' · '),
                  style: t.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textMuted,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// small states
// ─────────────────────────────────────────────

class _SmallLoading extends StatelessWidget {
  const _SmallLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 6),
      child: LinearProgressIndicator(
        minHeight: 2.5,
        color: AppTheme.cyan400,
        backgroundColor: Colors.transparent,
      ),
    );
  }
}

class _SmallError extends StatelessWidget {
  const _SmallError({required this.msg});
  final String msg;

  @override
  Widget build(BuildContext context) {
    return Text(
      '로드 실패: $msg',
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppTheme.red,
          ),
    );
  }
}

class _SmallEmpty extends StatelessWidget {
  const _SmallEmpty({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppTheme.textMuted,
          ),
    );
  }
}
