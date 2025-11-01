// lib/presentation/sheets/asset_detail_sheet.dart
//
// AssetDetailSheet
// - 자산 리스트 / 지도에서 공통으로 띄우는 미니 시트
// - 자산 기본 정보 + 추정가 + 소유자 몇 명 + 신고서 출처
// - DI는 건드리지 않는다. 이미 존재한다고 가정된 2개 provider만 쓴다:
//
//   ref.watch(kwAssetDetailProvider(assetId));  // 풀 디테일 우선 (AssetDetailVM)
//   ref.watch(kwAssetPreviewProvider(assetId)); // 없으면 프리뷰로 폴백 (Asset?)
//
// - 테마는 K-Whale navy/cyan 톤

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart';
import '../../core/common/kw_types.dart';
import '../../domain/entities/asset.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/utils/amount_formatter.dart';

Future<void> showAssetDetailSheet(
  BuildContext context, {
  required String assetId,
  VoidCallback? onViewOwners,
  VoidCallback? onViewFilings,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) {
      return ProviderScope(
        parent: ProviderScope.containerOf(context),
        child: _AssetDetailSheet(
          assetId: assetId,
          onViewOwners: onViewOwners,
          onViewFilings: onViewFilings,
        ),
      );
    },
  );
}

class _AssetDetailSheet extends ConsumerWidget {
  const _AssetDetailSheet({
    required this.assetId,
    this.onViewOwners,
    this.onViewFilings,
  });

  final String assetId;
  final VoidCallback? onViewOwners;
  final VoidCallback? onViewFilings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(kwAssetDetailProvider(assetId));
    final previewAsync = ref.watch(kwAssetPreviewProvider(assetId));

    return DraggableScrollableSheet(
      initialChildSize: 0.34,
      minChildSize: 0.30,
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
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16 + 8),
                  children: [
                    // ── 헤더: 디테일 > 프리뷰 순서 ──
                    detailAsync.when(
                      data: (vm) {
                        if (vm != null) {
                          return _Header.fromDetail(vm);
                        }
                        // 디테일이 null이면 프리뷰로
                        return previewAsync.when(
                          data: (p) => _Header.fromPreview(p),
                          loading: () => const _HeaderLoading(),
                          error: (e, st) =>
                              _HeaderError(message: e.toString()),
                        );
                      },
                      loading: () {
                        // 디테일 로딩 중이면 프리뷰라도 보여줌
                        return previewAsync.maybeWhen(
                          data: (p) => _Header.fromPreview(p),
                          orElse: () => const _HeaderLoading(),
                        );
                      },
                      error: (e, st) {
                        // 디테일 에러면 프리뷰 한 번 더
                        return previewAsync.maybeWhen(
                          data: (p) => _Header.fromPreview(p),
                          orElse: () => _HeaderError(message: e.toString()),
                        );
                      },
                    ),
                    const SizedBox(height: 14),

                    // ── 소유자 섹션 ──
                    Text(
                      '소유자',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppTheme.textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                    const SizedBox(height: 6),
                    detailAsync.when(
                      data: (vm) {
                        if (vm == null) {
                          return const _SmallEmpty(label: '등록된 소유자가 없습니다.');
                        }
                        // ✅ 실제 구조: AssetDetailVM.ownerPersons
                        final owners = vm.ownerPersons;
                        if (owners.isEmpty) {
                          return const _SmallEmpty(label: '등록된 소유자가 없습니다.');
                        }
                        final top = owners.take(3).toList();
                        return Column(
                          children: [
                            ...top.map((o) => _OwnerRow(owner: o)),
                            if (owners.length > 3 && onViewOwners != null)
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: onViewOwners,
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    minimumSize: const Size(0, 0),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text(
                                    '전체 소유자 보기',
                                    style: TextStyle(
                                      color: AppTheme.cyan400,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                      loading: () => const _SmallLoading(),
                      error: (e, st) => _SmallError(msg: e.toString()),
                    ),

                    const SizedBox(height: 14),

                    // ── 신고서 출처 섹션 ──
                    Text(
                      '신고서 출처',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppTheme.textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                    const SizedBox(height: 6),
                    detailAsync.when(
                      data: (vm) {
                        // 실제 VM엔 filingMeta 하나만 있음
                        final meta = vm?.filingMeta;
                        if (meta == null) {
                          return const _SmallEmpty(label: '연결된 신고서가 없습니다.');
                        }
                        return Column(
                          children: [
                            _FilingMetaRow(meta: meta),
                            if (onViewFilings != null)
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: onViewFilings,
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    minimumSize: const Size(0, 0),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text(
                                    '모든 신고서 보기',
                                    style: TextStyle(
                                      color: AppTheme.cyan400,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                      loading: () => const _SmallLoading(),
                      error: (e, st) => _SmallError(msg: e.toString()),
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

// ─────────────────────────────────────
// Header
// ─────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.kind,
    required this.value,
  });

  // 디테일 → 실제로는 AssetDetailVM.asset 을 기준으로 만든다
  factory _Header.fromDetail(AssetDetailVM vm) {
    final asset = vm.asset;
    final name = asset.detail?.trim().isNotEmpty == true
        ? asset.detail!.trim()
        : (asset.address?.trim().isNotEmpty == true
            ? asset.address!.trim()
            : '자산');
    final kind = asset.category.trim().isNotEmpty
        ? asset.category.trim()
        : asset.typeName.trim();
    final value = asset.valuation;
    return _Header(name: name, kind: kind, value: value);
  }

  // 프리뷰 → Asset 으로부터 만든다
  factory _Header.fromPreview(Asset? a) {
    if (a == null) {
      return const _Header(name: '자산', kind: '', value: 0);
    }
    final name = a.detail?.trim().isNotEmpty == true
        ? a.detail!.trim()
        : (a.address?.trim().isNotEmpty == true
            ? a.address!.trim()
            : '자산');
    final kind = a.category.trim().isNotEmpty
        ? a.category.trim()
        : a.typeName.trim();
    final value = a.valuation;
    return _Header(name: name, kind: kind, value: value);
  }

  final String name;
  final String kind;
  final int value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 아이콘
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
          child: const Icon(
            Icons.pie_chart_outline_rounded,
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
                name,
                style: t.textTheme.titleMedium?.copyWith(
                  color: AppTheme.textOnDark,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (kind.isNotEmpty)
                Text(
                  kind,
                  style: t.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textMuted,
                      ),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    '추정가',
                    style: t.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    value > 0
                        ? AmountFormatter.formatWonCompact(value)
                        : '—',
                    style: t.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textOnDark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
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
      '자산 로딩 실패: $message',
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppTheme.red,
          ),
    );
  }
}

// ─────────────────────────────────────
// 소유자 row (AssetDetailVM.ownerPersons 기준)
// ─────────────────────────────────────

class _OwnerRow extends StatelessWidget {
  const _OwnerRow({required this.owner});

  // ownerPersons[i] = {
  //   'id': 'kw_person_abc',
  //   'name': '홍길동',
  //   'org': '국회',
  //   'title': '의원',
  // }
  final Map<String, dynamic> owner;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final name = (owner['name'] ?? owner['personName'] ?? '이름 없음').toString();
    final title = (owner['title'] ?? owner['position'] ?? '').toString();
    final org = (owner['org'] ?? owner['organization'] ?? '').toString();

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
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: AppTheme.cyan500.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(99),
            ),
            alignment: Alignment.center,
            child: Text(
              name.isNotEmpty ? name.characters.first : '?',
              style: t.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textOnDark,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: t.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.textOnDark,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (title.isNotEmpty || org.isNotEmpty)
                  Text(
                    [title, org].where((e) => e.isNotEmpty).join(' · '),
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

// ─────────────────────────────────────
// 신고서 row (AssetDetailVM.filingMeta 기준)
// ─────────────────────────────────────

class _FilingMetaRow extends StatelessWidget {
  const _FilingMetaRow({required this.meta});
  final Map<String, dynamic> meta;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    final id = (meta['filingId'] ?? meta['id'] ?? '').toString();
    final personId = (meta['personId'] ?? '').toString();
    final registered = (meta['registeredDate'] ?? meta['date'] ?? '').toString();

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
            color: AppTheme.cyan300,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '공직자 재산 신고서',
                  style: t.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.textOnDark,
                      ),
                ),
                Text(
                  [
                    if (id.isNotEmpty) id,
                    if (personId.isNotEmpty) personId,
                    if (registered.isNotEmpty) registered,
                  ].join(' · '),
                  style: t.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textMuted,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────
// small states
// ─────────────────────────────────────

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
