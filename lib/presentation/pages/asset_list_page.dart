// lib/presentation/pages/asset_list_page.dart
//
// AssetListPage
// - 데이터 계산은 전부 lib/core/di/kw_providers.dart 에서 끝남
// - 여기서는 상태(필터, 검색어, visibleCount)만 들고 watch()만 한다

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/utils/amount_formatter.dart';

class AssetListPage extends ConsumerStatefulWidget {
  const AssetListPage({super.key});

  @override
  ConsumerState<AssetListPage> createState() => _AssetListPageState();
}

class _AssetListPageState extends ConsumerState<AssetListPage> {
  final _searchCtrl = TextEditingController();

  AssetKind _kind = AssetKind.all;
  AssetSort _sort = AssetSort.amountDesc;
  String _year = '전체';
  int _visibleCount = 80;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final rawAsync = ref.watch(kwAllAssetsProvider);

    return Scaffold(
      backgroundColor: AppTheme.navy900,
      appBar: AppBar(
        backgroundColor: AppTheme.navy900,
        elevation: 0,
        titleSpacing: 0,
        title: Text(
          '자산 전체',
          style: t.textTheme.titleMedium?.copyWith(
                color: AppTheme.textOnDark,
                fontWeight: FontWeight.w600,
              ),
        ),
      ),
      body: rawAsync.when(
        loading: () => const _LoadingView(),
        error: (e, st) => _ErrorView(message: e.toString()),
        data: (_) {
          // 1) 연도 목록
          final years = ref.watch(kwAssetYearsProvider);

          // 2) 현재 필터 쿼리
          final query = AssetListQuery(
            kind: _kind,
            year: _year,
            sort: _sort,
            query: _searchCtrl.text.trim(),
          );

          // 3) 페이징까지 적용된 VM
          final vm = ref.watch(
            kwAssetListPagedProvider(
              AssetListViewArgs(
                query: query,
                visibleCount: _visibleCount,
              ),
            ),
          );

          return Column(
            children: [
              // 상단 컨트롤
              Container(
                color: AppTheme.navy900,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '총 ${vm.total}건',
                      style: t.textTheme.bodySmall?.copyWith(
                            color: AppTheme.textMuted,
                          ),
                    ),
                    const SizedBox(height: 10),
                    _FilterBar(
                      selectedKind: _kind,
                      onKindChanged: (k) {
                        setState(() {
                          _kind = k;
                          _visibleCount = 80;
                        });
                      },
                      selectedYear: _year,
                      onYearChanged: (y) {
                        setState(() {
                          _year = y;
                          _visibleCount = 80;
                        });
                      },
                      selectedSort: _sort,
                      onSortChanged: (s) {
                        setState(() {
                          _sort = s;
                          _visibleCount = 80;
                        });
                      },
                      years: years,
                    ),
                    const SizedBox(height: 10),
                    _SearchField(
                      controller: _searchCtrl,
                      onSubmit: (_) {
                        setState(() {
                          _visibleCount = 80;
                        });
                      },
                      onClear: () {
                        _searchCtrl.clear();
                        setState(() {
                          _visibleCount = 80;
                        });
                      },
                      onChanged: (_) {
                        setState(() {
                          _visibleCount = 80;
                        });
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),

              // 리스트
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16 + 32),
                  itemCount: vm.items.length + (vm.hasMore ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    if (index >= vm.items.length) {
                      // 더 보기
                      return _LoadMoreTile(
                        onTap: () {
                          setState(() {
                            _visibleCount += 80;
                          });
                        },
                        left: vm.left,
                      );
                    }

                    final item = vm.items[index];
                    return _AssetTile(
                      vm: item,
                      onTap: () {
                        // TODO: showAssetDetailSheet(context, assetId: item.id);
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// ─────────────────────────────────────────────
/// 아래는 UI만
/// ─────────────────────────────────────────────

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onSubmit,
    required this.onClear,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSubmit;
  final VoidCallback onClear;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return TextField(
      controller: controller,
      style: t.textTheme.bodyMedium?.copyWith(
            color: AppTheme.textOnDark,
          ),
      decoration: InputDecoration(
        hintText: '자산명 / 보유자 / 주소…',
        hintStyle: t.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textMuted,
            ),
        prefixIcon: const Icon(
          Icons.search,
          color: AppTheme.textMuted,
        ),
        suffixIcon: controller.text.isNotEmpty
            ? IconButton(
                icon: const Icon(
                  Icons.close,
                  size: 18,
                  color: AppTheme.textMuted,
                ),
                onPressed: onClear,
              )
            : null,
        filled: true,
        fillColor: AppTheme.navy800,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderSide: const BorderSide(
            color: AppTheme.navy700,
            width: 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: const BorderSide(
            color: AppTheme.cyan500,
            width: 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      onSubmitted: onSubmit,
      onChanged: onChanged,
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.selectedKind,
    required this.onKindChanged,
    required this.selectedYear,
    required this.onYearChanged,
    required this.selectedSort,
    required this.onSortChanged,
    required this.years,
  });

  final AssetKind selectedKind;
  final ValueChanged<AssetKind> onKindChanged;
  final String selectedYear;
  final ValueChanged<String> onYearChanged;
  final AssetSort selectedSort;
  final ValueChanged<AssetSort> onSortChanged;
  final List<String> years;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final k in AssetKind.values) ...[
            _Chip(
              label: _kindLabel(k),
              selected: selectedKind == k,
              onTap: () => onKindChanged(k),
            ),
            const SizedBox(width: 6),
          ],
          _Chip(
            label: selectedYear,
            icon: Icons.calendar_today_outlined,
            onTap: () async {
              final picked = await _pickYear(context, selectedYear);
              if (picked != null) {
                onYearChanged(picked);
              }
            },
          ),
          const SizedBox(width: 6),
          _Chip(
            label: _sortLabel(selectedSort),
            icon: Icons.swap_vert_rounded,
            onTap: () async {
              final picked = await _pickSort(context, selectedSort);
              if (picked != null) {
                onSortChanged(picked);
              }
            },
          ),
        ],
      ),
    );
  }

  String _kindLabel(AssetKind k) {
    switch (k) {
      case AssetKind.all:
        return '전체';
      case AssetKind.deposit:
        return '예금';
      case AssetKind.securities:
        return '증권';
      case AssetKind.crypto:
        return '코인';
      case AssetKind.liability:
        return '채무';
      case AssetKind.land:
        return '토지';
      case AssetKind.building:
        return '건물';
      case AssetKind.other:
        return '기타';
    }
  }

  String _sortLabel(AssetSort s) {
    switch (s) {
      case AssetSort.amountDesc:
        return '금액⬇';
      case AssetSort.amountAsc:
        return '금액⬆';
      case AssetSort.nameAsc:
        return '이름';
    }
  }

  Future<String?> _pickYear(BuildContext context, String current) async {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.navy900,
      builder: (_) {
        return SafeArea(
          child: ListView(
            children: [
              for (final y in years)
                ListTile(
                  title: Text(
                    y,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: AppTheme.textOnDark),
                  ),
                  trailing: y == current
                      ? const Icon(Icons.check,
                          color: AppTheme.cyan400, size: 20)
                      : null,
                  onTap: () => Navigator.pop(context, y),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<AssetSort?> _pickSort(
      BuildContext context, AssetSort current) async {
    final items = <(AssetSort, String)>[
      (AssetSort.amountDesc, '금액 높은순'),
      (AssetSort.amountAsc, '금액 낮은순'),
      (AssetSort.nameAsc, '이름순 (가나다)'),
    ];
    return showModalBottomSheet<AssetSort>(
      context: context,
      backgroundColor: AppTheme.navy900,
      builder: (_) {
        return SafeArea(
          child: ListView(
            children: [
              for (final (val, label) in items)
                ListTile(
                  title: Text(
                    label,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: AppTheme.textOnDark),
                  ),
                  trailing: val == current
                      ? const Icon(Icons.check,
                          color: AppTheme.cyan400, size: 20)
                      : null,
                  onTap: () => Navigator.pop(context, val),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    this.icon,
    this.selected = false,
    this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? AppTheme.cyan400.withOpacity(0.18) : AppTheme.navy800;
    final border =
        selected ? AppTheme.cyan400.withOpacity(0.6) : AppTheme.navy700;
    final fg = selected ? AppTheme.textOnDark : AppTheme.textMuted;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AssetTile extends StatelessWidget {
  const _AssetTile({
    required this.vm,
    this.onTap,
  });

  final AssetRowVM vm;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.navy800,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.navy700, width: 1),
        ),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(
          children: [
            _KindBadge(kind: vm.kind),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    vm.title,
                    style: t.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textOnDark,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                  if (vm.subtitle != null && vm.subtitle!.trim().isNotEmpty)
                    Text(
                      vm.subtitle!,
                      style: t.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textMuted,
                        height: 1.3,
                      ),
                    ),
                  Text(
                    vm.owner,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted.withOpacity(0.9),
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  AmountFormatter.formatWonShort(vm.amount),
                  style: t.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textOnDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  vm.year,
                  style: t.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _KindBadge extends StatelessWidget {
  const _KindBadge({required this.kind});
  final AssetKind kind;

  @override
  Widget build(BuildContext context) {
    String text;
    switch (kind) {
      case AssetKind.all:
        text = '자산';
        break;
      case AssetKind.deposit:
        text = '예금';
        break;
      case AssetKind.securities:
        text = '증권';
        break;
      case AssetKind.crypto:
        text = '코인';
        break;
      case AssetKind.liability:
        text = '채무';
        break;
      case AssetKind.land:
        text = '토지';
        break;
      case AssetKind.building:
        text = '건물';
        break;
      case AssetKind.other:
        text = '기타';
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.navy700,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppTheme.textOnDark,
              fontWeight: FontWeight.w500,
            ),
      ),
    );
  }
}

class _LoadMoreTile extends StatelessWidget {
  const _LoadMoreTile({
    required this.onTap,
    required this.left,
  });

  final VoidCallback onTap;
  final int left;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      style: TextButton.styleFrom(
        backgroundColor: AppTheme.navy800,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppTheme.navy700),
        ),
        padding: const EdgeInsets.symmetric(vertical: 10),
      ),
      onPressed: onTap,
      child: Text(
        '더 보기 (+$left)',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppTheme.cyan400,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: AppTheme.cyan400,
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          '에러: $message',
          style: t.textTheme.bodySmall?.copyWith(
                color: AppTheme.red,
              ),
        ),
      ),
    );
  }
}
