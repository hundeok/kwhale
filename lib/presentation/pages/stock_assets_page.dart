// lib/presentation/pages/stock_assets_page.dart
//
// 증권(주식) 전용 전체 리스트 (그룹핑 버전)
// - kwAllAssetsProvider 에서 Asset[] 가져옴
// - "증권/stock/security" 계열만 뽑아서
//   1) 종목명 캐논컬라이즈 → 2) 종목별로 합치기 → 3) 보유자 수 세기
// - 탭하면 그 종목의 보유자 목록 바텀시트로
//
// ✅ 2025-10 리비전
// - Asset 도메인 필드에 맞춰서 ownerName, type 같은 미존재 필드 제거
// - category / typeName 기반으로 stock 판정
// - owner 문자열 노멀라이즈
// - 정렬 옵션 추가 (보유액, 변동, 인원) + desc/asc 토글
// - 기본 정렬: 인원 많은 순(desc)

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart';
import '../../domain/entities/asset.dart';
import '../../shared/theme/app_theme.dart';
import '../sheets/asset_detail_sheet.dart' show showAssetDetailSheet;

enum _StockSortField { holders, valuation, diff }

class StockAssetsPage extends ConsumerStatefulWidget {
  const StockAssetsPage({super.key});

  @override
  ConsumerState<StockAssetsPage> createState() => _StockAssetsPageState();
}

class _StockAssetsPageState extends ConsumerState<StockAssetsPage> {
  String _query = '';
  bool _desc = true;
  _StockSortField _sortField = _StockSortField.holders; // 기본: 인원 많은순

  @override
  Widget build(BuildContext context) {
    final asyncAll = ref.watch(kwAllAssetsProvider);

    return Scaffold(
      backgroundColor: AppTheme.navy900,
      appBar: AppBar(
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
          '증권',
          style: TextStyle(
            color: AppTheme.textOnDark,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          // 정렬 필드 선택
          PopupMenuButton<_StockSortField>(
            icon: const Icon(Icons.sort_rounded, color: AppTheme.textOnDark),
            color: AppTheme.navy800,
            onSelected: (v) => setState(() => _sortField = v),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _StockSortField.holders,
                child: Row(
                  children: [
                    if (_sortField == _StockSortField.holders)
                      const Icon(Icons.check, size: 16),
                    if (_sortField != _StockSortField.holders)
                      const SizedBox(width: 16),
                    const Text('인원', style: TextStyle(color: AppTheme.textOnDark)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: _StockSortField.valuation,
                child: Row(
                  children: [
                    if (_sortField == _StockSortField.valuation)
                      const Icon(Icons.check, size: 16),
                    if (_sortField != _StockSortField.valuation)
                      const SizedBox(width: 16),
                    const Text('보유액', style: TextStyle(color: AppTheme.textOnDark)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: _StockSortField.diff,
                child: Row(
                  children: [
                    if (_sortField == _StockSortField.diff)
                      const Icon(Icons.check, size: 16),
                    if (_sortField != _StockSortField.diff)
                      const SizedBox(width: 16),
                    const Text('변동', style: TextStyle(color: AppTheme.textOnDark)),
                  ],
                ),
              ),
            ],
          ),
          // 오름/내림
          IconButton(
            onPressed: () => setState(() => _desc = !_desc),
            icon: Icon(
              _desc ? Icons.south_rounded : Icons.north_rounded,
              color: AppTheme.textOnDark,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // 검색박스
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              style: const TextStyle(color: AppTheme.textOnDark),
              decoration: InputDecoration(
                hintText: '종목명 또는 보유자명으로 검색...',
                hintStyle: const TextStyle(color: AppTheme.textMuted),
                filled: true,
                fillColor: AppTheme.navy800,
                prefixIcon: const Icon(Icons.search, color: AppTheme.textMuted),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppTheme.navy700),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppTheme.navy700),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppTheme.cyan500),
                ),
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
          Expanded(
            child: asyncAll.when(
              data: (all) {
                // 1) 증권만
                final stocks =
                    all.whereType<Asset>().where(_isStockAsset).toList();

                // 2) 종목명으로 그룹핑
                final Map<String, _StockGroup> grouped = {};
                for (final a in stocks) {
                  final key = _canonicalStockName(a);
                  final g = grouped.putIfAbsent(
                    key,
                    () => _StockGroup(
                      stockName: key,
                      assets: <Asset>[],
                      holders: <_StockHolder>[],
                    ),
                  );

                  g.assets.add(a);
                  g.totalValuation += a.valuation;
                  g.totalDifference += a.difference;

                  g.holders.add(
                    _StockHolder(
                      owner: _normalizeOwner(a.owner),
                      declaredPeriod: a.declaredPeriod,
                      valuation: a.valuation,
                      difference: a.difference,
                      asset: a,
                    ),
                  );
                }

                // 3) 검색
                var groups = grouped.values.toList();
                if (_query.isNotEmpty) {
                  final q = _query.toLowerCase();
                  groups = groups.where((g) {
                    final inName = g.stockName.toLowerCase().contains(q);
                    final inHolders = g.holders.any(
                      (h) => h.owner.toLowerCase().contains(q),
                    );
                    return inName || inHolders;
                  }).toList();
                }

                // 4) 정렬
                groups.sort((a, b) {
                  int cmp;
                  switch (_sortField) {
                    case _StockSortField.holders:
                      cmp = a.holderCount.compareTo(b.holderCount);
                      break;
                    case _StockSortField.valuation:
                      cmp = a.totalValuation.compareTo(b.totalValuation);
                      break;
                    case _StockSortField.diff:
                      cmp = a.totalDifference.compareTo(b.totalDifference);
                      break;
                  }
                  return _desc ? -cmp : cmp;
                });

                if (groups.isEmpty) {
                  return const Center(
                    child: Text(
                      '증권 데이터가 없습니다.',
                      style: TextStyle(color: AppTheme.textMuted),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
                  itemCount: groups.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final g = groups[index];
                    return _StockGroupRow(
                      group: g,
                      onTap: () {
                        _showHoldersSheet(context, g);
                      },
                    );
                  },
                );
              },
              loading: () => const Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.cyan600,
                ),
              ),
              error: (e, _) => Center(
                child: Text(
                  'Error: $e',
                  style: const TextStyle(color: AppTheme.red),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 증권 판정
  bool _isStockAsset(Asset a) {
    final c = a.category.trim().toLowerCase();
    final t = a.typeName.trim().toLowerCase();
    return c.contains('stock') ||
        c.contains('security') ||
        c.contains('증권') ||
        t.contains('stock') ||
        t.contains('security') ||
        t.contains('share') ||
        t.contains('shares') ||
        t.contains('지분');
  }

  // "안랩 1,860,000주" → "안랩"
  String _canonicalStockName(Asset a) {
    final base = (a.detail != null && a.detail!.trim().isNotEmpty)
        ? a.detail!.trim()
        : a.typeName.trim();

    if (base.isEmpty) return '미분류 증권';

    final raw = base
        .replaceAll('\n', ' ')
        .replaceAll('\r', ' ')
        .replaceAll('  ', ' ')
        .trim();

    final tokens = raw.split(' ');
    if (tokens.length == 1) {
      return raw;
    }

    final cleaned = <String>[];
    for (final tk in tokens) {
      final low = tk.toLowerCase();
      final onlyNum = low.replaceAll(RegExp(r'[0-9,\.]'), '');
      if (onlyNum.isEmpty ||
          low.contains('주') ||
          low.contains('share') ||
          low.contains('shares')) {
        break;
      }
      cleaned.add(tk);
    }

    if (cleaned.isEmpty) {
      return tokens.first;
    }
    return cleaned.join(' ');
  }

  String _normalizeOwner(String owner) {
    final v = owner.trim();
    if (v.isEmpty) return '소유자 미상';
    return v;
  }

  void _showHoldersSheet(BuildContext context, _StockGroup group) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return Container(
          decoration: const BoxDecoration(
            color: AppTheme.navy900,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: AppTheme.navy700,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${group.stockName} (${group.holderCount}명)',
                          style: const TextStyle(
                            color: AppTheme.textOnDark,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppTheme.textOnDark,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    style: const TextStyle(color: AppTheme.textOnDark),
                    decoration: InputDecoration(
                      hintText: '보유자명, 기관명, 직책으로 검색...',
                      hintStyle: const TextStyle(color: AppTheme.textMuted),
                      filled: true,
                      fillColor: AppTheme.navy800,
                      prefixIcon:
                          const Icon(Icons.search, color: AppTheme.textMuted),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppTheme.navy700),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppTheme.navy700),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppTheme.cyan500),
                      ),
                    ),
                    onChanged: (v) {
                      // 필요하면 여기서 StatefulBottomSheet 로 바꿔서 필터
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: group.holders.length,
                    itemBuilder: (context, index) {
                      final h = group.holders[index];
                      return _HolderTile(holder: h);
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ───────────────────────────────
// 모델들
// ───────────────────────────────

class _StockGroup {
  _StockGroup({
    required this.stockName,
    required this.assets,
    required this.holders,
  });

  final String stockName;
  final List<Asset> assets;
  final List<_StockHolder> holders;

  int totalValuation = 0;
  int totalDifference = 0;

  int get holderCount => holders.length;
}

class _StockHolder {
  _StockHolder({
    required this.owner,
    required this.declaredPeriod,
    required this.valuation,
    required this.difference,
    required this.asset,
  });

  final String owner;
  final String declaredPeriod;
  final int valuation;
  final int difference;
  final Asset asset;
}

// ───────────────────────────────
// 리스트 한 줄 (그룹)
// ───────────────────────────────

class _StockGroupRow extends StatelessWidget {
  const _StockGroupRow({
    required this.group,
    this.onTap,
  });

  final _StockGroup group;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final diff = group.totalDifference;
    final diffText = diff == 0 ? '0' : _formatKRW(diff);
    final diffColor =
        diff == 0 ? AppTheme.textMuted : (diff > 0 ? AppTheme.green : AppTheme.red);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.navy800,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.navy700, width: 1),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            // 종목명
            Expanded(
              child: Text(
                group.stockName,
                style: const TextStyle(
                  color: AppTheme.textOnDark,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 10),
            // 총 보유액 / 변동
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _formatKRW(group.totalValuation),
                  style: const TextStyle(
                    color: AppTheme.textOnDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  diffText,
                  style: TextStyle(
                    color: diffColor,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 8),
            // 보유자 수
            Text(
              '${group.holderCount}명',
              style: const TextStyle(
                color: AppTheme.textMuted,
                fontSize: 12,
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.textMuted,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }

  static String _formatKRW(int v) {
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
}

// ───────────────────────────────
// 보유자 타일 (바텀시트 안)
// ───────────────────────────────

class _HolderTile extends StatelessWidget {
  const _HolderTile({required this.holder});

  final _StockHolder holder;

  @override
  Widget build(BuildContext context) {
    final diff = holder.difference;
    final diffText = diff == 0 ? '0' : _formatKRW(diff);
    final diffColor =
        diff == 0 ? AppTheme.textMuted : (diff > 0 ? AppTheme.green : AppTheme.red);

    return InkWell(
      onTap: () {
        showAssetDetailSheet(
          context,
          assetId: holder.asset.id,
        );
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
          color: AppTheme.navy800,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.navy700, width: 1),
        ),
        child: Row(
          children: [
            // 왼쪽: 이름/시점
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    holder.owner.isNotEmpty ? holder.owner : '소유자 미상',
                    style: const TextStyle(
                      color: AppTheme.textOnDark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    holder.declaredPeriod,
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            // 보유액/변동
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _formatKRW(holder.valuation),
                  style: const TextStyle(
                    color: AppTheme.textOnDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  diffText,
                  style: TextStyle(
                    color: diffColor,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.textMuted,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }

  static String _formatKRW(int v) {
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
}
