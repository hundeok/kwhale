// lib/presentation/sheets/filing_detail_sheet.dart
//
// FilingDetailSheet
// - 타임라인 / 인물 상세에서 신고서 한 건 눌렀을 때 띄우는 미니/풀 시트
// - DI 안 건드림. => 호출하는 쪽에서 FilingVM 하나 넘겨주는 구조.
//   (나중에 DI에 kwFilingDetailProvider 따로 파면 그때 교체하면 됨)
// - 기본 레이아웃:
//    1) 상단 헤더 (제목, 연도, 제출일, 상태)
//    2) 신고자 정보 (이름, 기관/부서, 직함 있으면)
//    3) 금액 요약 (총자산 / 총부채 / 순자산)
//    4) 서브 섹션 (비고/메모, 첨부, 원본 링크 등)
// - 테마: K-Whale navy/cyan 톤
//
// 사용 예:
//   await showFilingDetailSheet(
//     context,
//     filing: filingVm,
//     onOpenPerson: () {
//       // 그 사람 전체 페이지 열기
//     },
//   );
//

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/common/kw_types.dart'; // FilingVM
import '../../shared/theme/app_theme.dart';
import '../../shared/utils/amount_formatter.dart';

Future<void> showFilingDetailSheet(
  BuildContext context, {
  required FilingVM filing,
  VoidCallback? onOpenPerson,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) {
      return ProviderScope(
        parent: ProviderScope.containerOf(context),
        child: FilingDetailSheet(
          filing: filing,
          onOpenPerson: onOpenPerson,
        ),
      );
    },
  );
}

class FilingDetailSheet extends ConsumerWidget {
  const FilingDetailSheet({
    super.key,
    required this.filing,
    this.onOpenPerson,
  });

  final FilingVM filing;
  final VoidCallback? onOpenPerson;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DraggableScrollableSheet(
      initialChildSize: 0.5,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scrollCtrl) {
        return Container(
          decoration: const BoxDecoration(
            color: AppTheme.navy900,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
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
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                  children: [
                    _HeaderBlock(filing: filing),
                    const SizedBox(height: 16),
                    _FilerBlock(
                      filing: filing,
                      onOpenPerson: onOpenPerson,
                    ),
                    const SizedBox(height: 16),
                    _AmountBlock(filing: filing),
                    const SizedBox(height: 16),
                    _MetaBlock(filing: filing),
                    const SizedBox(height: 16),
                    _AttachmentBlock(filing: filing),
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
// 1) Header
// ─────────────────────────────────────────────
class _HeaderBlock extends StatelessWidget {
  const _HeaderBlock({required this.filing});

  final FilingVM filing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final title = filing.title ?? filing.formName ?? '재산 신고서';
    final year = (filing.year ?? filing.reportYear)?.toString();
    final submitted = filing.submittedAt ?? filing.createdAt ?? '';
    final status = filing.status ?? 'submitted';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppTheme.cyan500.withOpacity(0.15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppTheme.cyan400.withOpacity(0.5),
            ),
          ),
          child: const Icon(
            Icons.description_outlined,
            color: AppTheme.cyan300,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: t.textTheme.titleMedium?.copyWith(
                  color: AppTheme.textOnDark,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  if (year != null) ...[
                    _Tag(label: '$year년'),
                    const SizedBox(width: 6),
                  ],
                  if (submitted.isNotEmpty)
                    Text(
                      submitted,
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
        _StatusBadge(status: status),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final s = status.toLowerCase();
    Color bg;
    Color fg;
    String label;

    if (s.contains('draft')) {
      bg = Colors.orange.withOpacity(0.12);
      fg = Colors.orange;
      label = '임시';
    } else if (s.contains('rejected') || s.contains('fail')) {
      bg = AppTheme.red.withOpacity(0.15);
      fg = AppTheme.red;
      label = '반려';
    } else {
      bg = AppTheme.cyan500.withOpacity(0.12);
      fg = AppTheme.cyan300;
      label = '제출';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withOpacity(0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// 2) Filer info
// ─────────────────────────────────────────────
class _FilerBlock extends StatelessWidget {
  const _FilerBlock({
    required this.filing,
    this.onOpenPerson,
  });

  final FilingVM filing;
  final VoidCallback? onOpenPerson;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final name = filing.filerName ?? filing.personName ?? '';
    final position = filing.filerPosition ?? filing.personPosition ?? '';
    final org = filing.organization ?? filing.department ?? '';
    final hasPerson = name.isNotEmpty && onOpenPerson != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '신고자',
          style: t.textTheme.bodySmall?.copyWith(
            color: AppTheme.textMuted,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: AppTheme.navy800,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.navy700),
          ),
          child: ListTile(
            dense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            leading: CircleAvatar(
              radius: 16,
              backgroundColor: AppTheme.cyan500.withOpacity(0.25),
              child: Text(
                name.isNotEmpty ? name.characters.first : '신',
                style: const TextStyle(
                  color: AppTheme.textOnDark,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
            title: Text(
              name.isNotEmpty ? name : '이름 없음',
              style: t.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textOnDark,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (position.isNotEmpty)
                  Text(
                    position,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted,
                    ),
                  ),
                if (org.isNotEmpty)
                  Text(
                    org,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted.withOpacity(0.9),
                    ),
                  ),
              ],
            ),
            trailing: hasPerson
                ? TextButton(
                    onPressed: onOpenPerson,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      minimumSize: const Size(0, 0),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      '인물 보기',
                      style: TextStyle(
                        color: AppTheme.cyan300,
                        fontSize: 12,
                      ),
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
// 3) Amount summary
// ─────────────────────────────────────────────
class _AmountBlock extends StatelessWidget {
  const _AmountBlock({required this.filing});

  final FilingVM filing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final totalAssets =
        filing.totalAssets ?? filing.estateTotal ?? filing.assetTotal ?? 0;
    final totalLiab = filing.totalLiabilities ?? filing.liabilityTotal ?? 0;
    final net = (totalAssets - totalLiab).clamp(0, double.infinity);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '금액 요약',
          style: t.textTheme.bodySmall?.copyWith(
            color: AppTheme.textMuted,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: _AmountCard(
                label: '총 자산',
                value: totalAssets,
                tone: AppTheme.cyan300,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _AmountCard(
                label: '총 부채',
                value: totalLiab,
                tone: AppTheme.red,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _AmountCard(
          label: '추정 순자산',
          value: net,
          tone: AppTheme.textOnDark,
          highlight: true,
        ),
      ],
    );
  }
}

class _AmountCard extends StatelessWidget {
  const _AmountCard({
    required this.label,
    required this.value,
    required this.tone,
    this.highlight = false,
  });

  final String label;
  final num value;
  final Color tone;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: highlight ? AppTheme.navy800 : AppTheme.navy800.withOpacity(0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color:
              highlight ? AppTheme.navy700 : AppTheme.navy700.withOpacity(0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: t.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textMuted,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            _formatAmount(value),
            style: t.textTheme.titleMedium?.copyWith(
                  color: tone,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }

  // 여기서만 쓰는 래퍼: 네가 만든 AmountFormatter에 맞춘다.
  String _formatAmount(num v) {
    return AmountFormatter.formatWonCompact(v);
  }
}

// ─────────────────────────────────────────────
// 4) Meta / notes
// ─────────────────────────────────────────────
class _MetaBlock extends StatelessWidget {
  const _MetaBlock({required this.filing});

  final FilingVM filing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final notes = filing.notes ?? filing.memo ?? filing.remark ?? '';
    final period = filing.period ?? '';
    final formCode = filing.formCode ?? '';

    final hasMeta = notes.isNotEmpty || period.isNotEmpty || formCode.isNotEmpty;
    if (!hasMeta) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '신고 정보',
          style: t.textTheme.bodySmall?.copyWith(
            color: AppTheme.textMuted,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.navy800,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.navy700),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (period.isNotEmpty) ...[
                _MetaRow(label: '신고 기간', value: period),
                const SizedBox(height: 4),
              ],
              if (formCode.isNotEmpty) ...[
                _MetaRow(label: '서식 코드', value: formCode),
                const SizedBox(height: 4),
              ],
              if (notes.isNotEmpty)
                Text(
                  notes,
                  style: t.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textOnDark.withOpacity(0.85),
                      ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: t.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textMuted,
                ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: t.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textOnDark,
                ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
// 5) Attachments / source
// ─────────────────────────────────────────────
class _AttachmentBlock extends StatelessWidget {
  const _AttachmentBlock({required this.filing});

  final FilingVM filing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final attachments = filing.attachments ?? const <String>[];
    final src = filing.sourceUrl ?? filing.originalUrl ?? '';

    if (attachments.isEmpty && src.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '첨부 / 원본',
          style: t.textTheme.bodySmall?.copyWith(
            color: AppTheme.textMuted,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: AppTheme.navy800,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.navy700),
          ),
          child: Column(
            children: [
              if (src.isNotEmpty)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.link, color: AppTheme.cyan300),
                  title: Text(
                    '원본 열기',
                    style: t.textTheme.bodyMedium?.copyWith(
                          color: AppTheme.textOnDark,
                        ),
                  ),
                  subtitle: Text(
                    '원문 페이지 / 포털',
                    style: t.textTheme.bodySmall?.copyWith(
                          color: AppTheme.textMuted,
                        ),
                  ),
                  onTap: () {
                    // launch는 여기서 안 함. 호출하는 쪽에서 구현.
                  },
                ),
              for (final a in attachments)
                ListTile(
                  dense: true,
                  leading:
                      const Icon(Icons.attachment, color: AppTheme.cyan300),
                  title: Text(
                    a,
                    style: t.textTheme.bodySmall?.copyWith(
                          color: AppTheme.textOnDark,
                        ),
                  ),
                  onTap: () {
                    // 동일하게 나중에 열기 구현
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
// shared small
// ─────────────────────────────────────────────
class _Tag extends StatelessWidget {
  const _Tag({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppTheme.navy700),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppTheme.textOnDark,
          fontSize: 11,
        ),
      ),
    );
  }
}
