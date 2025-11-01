// lib/presentation/pages/asset_category_page.dart
//
// 자산 카테고리별 전체 리스트
// - kwAllAssetsProvider 에서 Asset[] 가져옴
// - category 파라미터로 들어온 값에 맞춰 필터
// - 검색(자산명/주소/소유자)
// - 정렬(금액, 신고시점, 이름) + asc/desc
// - 탭하면 asset_detail_sheet 로 이동
//
// ✅ 2025-10 완성형
// - 도메인 Asset 필드만 사용 (type, ownerName 이런 거 안 씀)
// - 카테고리 매칭: security / digitalAsset / realEstate / deposit / vehicle ... 전부 수용
// - declaredPeriod 없을 때도 안전하게 표시
// ✅ 2025-10-31: 크립토(digitalAsset) 매칭 보강
//   - category 뿐 아니라 typeName / type / subType / detail 에서도 코인/토큰/NFT/가상자산 키워드 탐지
//   - 옛 덤프의 digital_asset / virtualAsset / crypto_asset 도 흡수

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart';
import '../../domain/entities/asset.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/utils/amount_formatter.dart';
import '../sheets/asset_detail_sheet.dart' show showAssetDetailSheet;

enum _AssetSortField { amount, period, name }

class AssetCategoryPage extends ConsumerStatefulWidget {
  const AssetCategoryPage({
    super.key,
    required this.category, // 'security' / 'digitalAsset' / 'realEstate' ...
    required this.title,
  });

  final String category;
  final String title;

  @override
  ConsumerState<AssetCategoryPage> createState() => _AssetCategoryPageState();
}

class _AssetCategoryPageState extends ConsumerState<AssetCategoryPage> {
  String _query = '';
  _AssetSortField _sortField = _AssetSortField.amount;
  bool _desc = true;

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
        title: Text(
          widget.title,
          style: const TextStyle(
            color: AppTheme.textOnDark,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          PopupMenuButton<_AssetSortField>(
            icon: const Icon(Icons.sort_rounded, color: AppTheme.textOnDark),
            color: AppTheme.navy800,
            onSelected: (v) => setState(() => _sortField = v),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _AssetSortField.amount,
                child: Row(
                  children: [
                    if (_sortField == _AssetSortField.amount)
                      const Icon(Icons.check, size: 16, color: AppTheme.textOnDark)
                    else
                      const SizedBox(width: 16),
                    const Text('금액', style: TextStyle(color: AppTheme.textOnDark)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: _AssetSortField.period,
                child: Row(
                  children: [
                    if (_sortField == _AssetSortField.period)
                      const Icon(Icons.check, size: 16, color: AppTheme.textOnDark)
                    else
                      const SizedBox(width: 16),
                    const Text('신고시점', style: TextStyle(color: AppTheme.textOnDark)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: _AssetSortField.name,
                child: Row(
                  children: [
                    if (_sortField == _AssetSortField.name)
                      const Icon(Icons.check, size: 16, color: AppTheme.textOnDark)
                    else
                      const SizedBox(width: 16),
                    const Text('이름', style: TextStyle(color: AppTheme.textOnDark)),
                  ],
                ),
              ),
            ],
          ),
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
          // 검색
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              style: const TextStyle(color: AppTheme.textOnDark),
              decoration: InputDecoration(
                hintText: '자산명, 주소, 소유자로 검색...',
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
                // 1) Asset만, 카테고리 필터
                var assets = all
                    .whereType<Asset>()
                    .where((a) => _matchCategory(a, widget.category))
                    .toList();

                // 2) 검색
                if (_query.isNotEmpty) {
                  final q = _query.toLowerCase();
                  assets = assets.where((a) {
                    final name = _assetName(a).toLowerCase();
                    final addr = a.address?.toLowerCase() ?? '';
                    final owner = a.owner.toLowerCase();
                    return name.contains(q) ||
                        addr.contains(q) ||
                        owner.contains(q);
                  }).toList();
                }

                // 3) 정렬
                assets.sort((a, b) {
                  int cmp;
                  switch (_sortField) {
                    case _AssetSortField.amount:
                      cmp = a.valuation.compareTo(b.valuation);
                      break;
                    case _AssetSortField.period:
                      cmp = _periodKey(a.declaredPeriod)
                          .compareTo(_periodKey(b.declaredPeriod));
                      break;
                    case _AssetSortField.name:
                      cmp = _assetName(a)
                          .toLowerCase()
                          .compareTo(_assetName(b).toLowerCase());
                      break;
                  }
                  return _desc ? -cmp : cmp;
                });

                if (assets.isEmpty) {
                  return const Center(
                    child: Text(
                      '해당 자산군 데이터가 없습니다.',
                      style: TextStyle(color: AppTheme.textMuted),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
                  itemCount: assets.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final a = assets[index];
                    return _AssetRowTile(
                      asset: a,
                      onTap: () {
                        showAssetDetailSheet(
                          context,
                          assetId: a.id,
                        );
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

  // 카테고리 매칭 (부동산은 기존 그대로, 크립토만 보강)
  bool _matchCategory(Asset a, String wantedRaw) {
    final actual = a.category.trim().toLowerCase();
    final w = wantedRaw.trim().toLowerCase();

    // ====== 증권 ======
    if (w == 'stock' || w == 'security' || w == 'securities' || w == '증권') {
      return actual == 'security' ||
          actual.contains('security') ||
          actual.contains('stock') ||
          actual.contains('증권');
    }

    // ====== 디지털자산 / 크립토 ======
    if (_isWantedCrypto(w)) {
      // 1) category 로 바로 잡히는 경우
      if (_isCryptoCategory(actual)) return true;
      // 2) type / typeName / subType / detail 끌어와서 잡는 경우
      final type = a.typeName.trim().toLowerCase();
      final subType = a.subType?.trim().toLowerCase() ?? '';
      final detail = a.detail?.trim().toLowerCase() ?? '';
      return _isCryptoField(type) ||
          _isCryptoField(subType) ||
          _isCryptoField(detail);
    }

    // ====== 부동산 (이건 너 말대로 완벽한 버전 그대로) ======
    if (w == 'realestate' ||
        w == 'real_estate' ||
        w == 'building' ||
        w == '부동산') {
      return actual == 'realestate' ||
          actual.contains('real') ||
          actual.contains('estate') ||
          actual.contains('building') ||
          actual.contains('부동산');
    }

    // ====== 예금/현금 ======
    if (w == 'deposit' || w == 'cash' || w == '예금' || w == '현금') {
      return actual == 'deposit' ||
          actual.contains('deposit') ||
          actual.contains('cash') ||
          actual.contains('예금');
    }

    // ====== 차량/동산 ======
    if (w == 'vehicle' || w == 'car' || w == 'movable' || w == '차량') {
      return actual == 'vehicle' ||
          actual.contains('vehicle') ||
          actual.contains('car') ||
          actual.contains('차량') ||
          actual.contains('movable');
    }

    // 기타는 그냥 직접 비교
    return actual == w;
  }

  // 사용자가 요청한 카테고리가 "크립토"인지
  bool _isWantedCrypto(String w) {
    return w == 'digitalasset' ||
        w == 'digital_asset' ||
        w == 'digital' ||
        w == 'crypto' ||
        w == 'cryptoasset' ||
        w == 'crypto_asset' ||
        w == '가상자산' ||
        w == '디지털자산' ||
        w == '가상화폐' ||
        w == 'virtualasset' ||
        w == 'virtual_asset';
  }

  // 자산 자체의 category 가 크립토 계열인지
  bool _isCryptoCategory(String actual) {
    return actual == 'digitalasset' ||
        actual == 'digital_asset' ||
        actual == 'crypto' ||
        actual == 'cryptoasset' ||
        actual == 'crypto_asset' ||
        actual == 'virtualasset' ||
        actual == 'virtual_asset' ||
        actual.contains('digital') ||
        actual.contains('crypto') ||
        actual.contains('virtual') ||
        actual.contains('가상') ||
        actual.contains('디지털');
  }

  // type / subType / detail 에서 크립토 냄새 나는지
  bool _isCryptoField(String v) {
    if (v.isEmpty) return false;
    // 영문 키워드
    if (v.contains('crypto')) return true;
    if (v.contains('coin')) return true;
    if (v.contains('token')) return true;
    if (v.contains('nft')) return true;
    if (v.contains('virtual')) return true;
    if (v.contains('defi')) return true;
    // 한글 키워드
    if (v.contains('가상자산')) return true;
    if (v.contains('가상화폐')) return true;
    if (v.contains('디지털자산')) return true;
    if (v.contains('코인')) return true;
    if (v.contains('비트코인')) return true;
    if (v.contains('이더리움')) return true;
    if (v.contains('토큰')) return true;
    return false;
  }

  // "2025-00" -> 202500, "0000-00" -> 0
  int _periodKey(String period) {
    if (period.isEmpty) return 0;
    final parts = period.split('-');
    if (parts.isEmpty) return 0;
    final y = int.tryParse(parts[0]) ?? 0;
    final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return y * 100 + m;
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
}

// ───────────────────────────────
// 리스트 한 줄
// ───────────────────────────────

class _AssetRowTile extends StatelessWidget {
  const _AssetRowTile({
    required this.asset,
    this.onTap,
  });

  final Asset asset;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final name = _assetName(asset);
    final owner =
        asset.owner.trim().isNotEmpty ? asset.owner.trim() : '소유자 미상';
    final sub =
        asset.address?.trim().isNotEmpty == true ? asset.address!.trim() : null;
    final amount = AmountFormatter.formatWonShort(asset.valuation);
    final period = asset.declaredPeriod.isNotEmpty
        ? asset.declaredPeriod
        : asset.updatedAt.toUtc().year.toString();

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.navy800,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.navy700, width: 1),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            // 왼쪽 텍스트
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      color: AppTheme.textOnDark,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$owner${sub != null ? ' · $sub' : ''}',
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            // 금액 + 신고시점
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  amount,
                  style: const TextStyle(
                    color: AppTheme.textOnDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  period,
                  style: const TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.textMuted,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  String _assetName(Asset a) {
    if (a.detail != null && a.detail!.trim().isNotEmpty) return a.detail!.trim();
    if (a.address != null && a.address!.trim().isNotEmpty) return a.address!.trim();
    if (a.typeName.trim().isNotEmpty) return a.typeName.trim();
    return '자산';
  }
}
