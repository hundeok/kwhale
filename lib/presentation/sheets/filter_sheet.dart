// lib/presentation/sheets/filter_sheet.dart
//
// FilterSheet (모바일 공통 필터)
// - 타입 / 연도 / 소유자 / 지역 4축
// - 지도/리스트/아카이브 어디서든 공통으로 쓸 수 있게 최소 계약으로 구성
// - DI 건드리지 않음. pure UI + 콜백
// - K-Whale navy/cyan 톤
//
// 사용 예:
//   await showFilterSheet(
//     context,
//     initial: const FilterSheetResult(
//       assetType: 'all',
//       year: 2025,
//       owner: 'all',
//       region: 'all',
//     ),
//     onApply: (res) {
//       // res.assetType / res.year / res.owner / res.region
//       // 여기서 provider 파라미터 갱신
//     },
//   );

import 'package:flutter/material.dart';
import '../../shared/theme/app_theme.dart';

/// 시트에서 돌려주는 결과 모델
class FilterSheetResult {
  final String assetType; // 'all' | 'real_estate' | 'securities' | 'deposit' | ...
  final int? year;        // null or 2025 ...
  final String owner;     // 'all' | 'self' | 'spouse' | 'family' | 'other'
  final String region;    // 'all' | 'seoul' | 'capital' | 'yeongnam' | ...

  const FilterSheetResult({
    this.assetType = 'all',
    this.year,
    this.owner = 'all',
    this.region = 'all',
  });

  FilterSheetResult copyWith({
    String? assetType,
    int? year,
    String? owner,
    String? region,
  }) {
    return FilterSheetResult(
      assetType: assetType ?? this.assetType,
      year: year ?? this.year,
      owner: owner ?? this.owner,
      region: region ?? this.region,
    );
  }
}

Future<void> showFilterSheet(
  BuildContext context, {
  FilterSheetResult? initial,
  required void Function(FilterSheetResult result) onApply,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) {
      return _FilterSheetBody(
        initial: initial ??
            const FilterSheetResult(
              assetType: 'all',
              year: null,
              owner: 'all',
              region: 'all',
            ),
        onApply: onApply,
      );
    },
  );
}

class _FilterSheetBody extends StatefulWidget {
  const _FilterSheetBody({
    required this.initial,
    required this.onApply,
  });

  final FilterSheetResult initial;
  final void Function(FilterSheetResult result) onApply;

  @override
  State<_FilterSheetBody> createState() => _FilterSheetBodyState();
}

class _FilterSheetBodyState extends State<_FilterSheetBody> {
  late FilterSheetResult _current;

  // 프리셋들
  static const _assetTypes = <({String id, String label})>[
    (id: 'all', label: '전체'),
    (id: 'real_estate', label: '부동산'),
    (id: 'securities', label: '증권'),
    (id: 'deposit', label: '예금/적금'),
    (id: 'vehicle', label: '차량'),
    (id: 'crypto', label: '디지털자산'),
    (id: 'other', label: '기타'),
  ];

  // 최근 연도 순
  static final _years = <int?>[
    null, // 전체
    DateTime.now().year,
    DateTime.now().year - 1,
    DateTime.now().year - 2,
    DateTime.now().year - 3,
    DateTime.now().year - 4,
    DateTime.now().year - 5,
  ];

  static const _owners = <({String id, String label})>[
    (id: 'all', label: '전체'),
    (id: 'self', label: '본인'),
    (id: 'spouse', label: '배우자'),
    (id: 'lineal', label: '직계'),
    (id: 'other', label: '기타'),
  ];

  static const _regions = <({String id, String label})>[
    (id: 'all', label: '전체'),
    (id: 'capital', label: '수도권'),
    (id: 'yeongnam', label: '영남'),
    (id: 'honam', label: '호남'),
    (id: 'chungcheong', label: '충청'),
    (id: 'gangwon', label: '강원'),
    (id: 'jeju', label: '제주'),
    (id: 'overseas', label: '해외'),
  ];

  @override
  void initState() {
    super.initState();
    _current = widget.initial;
  }

  void _apply() {
    widget.onApply(_current);
    Navigator.of(context).maybePop();
  }

  void _reset() {
    setState(() {
      _current = const FilterSheetResult(
        assetType: 'all',
        year: null,
        owner: 'all',
        region: 'all',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.62,
      minChildSize: 0.45,
      maxChildSize: 0.9,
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
              const SizedBox(height: 10),
              // 헤더
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const Text(
                      '필터',
                      style: TextStyle(
                        color: AppTheme.textOnDark,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _reset,
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.textMuted,
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('초기화'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    // 1) 타입
                    const _SectionTitle('자산 타입'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final t in _assetTypes)
                          _FilterChip(
                            label: t.label,
                            selected: _current.assetType == t.id,
                            icon: _iconForAssetType(t.id),
                            onTap: () {
                              setState(() {
                                _current = _current.copyWith(assetType: t.id);
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 2) 연도
                    const _SectionTitle('신고 연도'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final y in _years)
                          _FilterChip(
                            label: y == null ? '전체' : '$y년',
                            selected: _current.year == y,
                            onTap: () {
                              setState(() {
                                _current = _current.copyWith(year: y);
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 3) 소유자
                    const _SectionTitle('소유자'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final o in _owners)
                          _FilterChip(
                            label: o.label,
                            selected: _current.owner == o.id,
                            onTap: () {
                              setState(() {
                                _current = _current.copyWith(owner: o.id);
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 4) 지역
                    const _SectionTitle('지역'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final r in _regions)
                          _FilterChip(
                            label: r.label,
                            selected: _current.region == r.id,
                            onTap: () {
                              setState(() {
                                _current = _current.copyWith(region: r.id);
                              });
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              // 하단 액션바
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: const BoxDecoration(
                  border: Border(
                    top: BorderSide(color: AppTheme.navy700, width: 0.6),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(
                            color: AppTheme.navy700,
                            width: 1,
                          ),
                          foregroundColor: AppTheme.textOnDark,
                          backgroundColor: Colors.transparent,
                        ),
                        child: const Text('닫기'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _apply,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.cyan500,
                          foregroundColor: Colors.black,
                          minimumSize: const Size.fromHeight(42),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          '적용하기',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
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

  static IconData? _iconForAssetType(String id) {
    switch (id) {
      case 'real_estate':
        return Icons.home_work_outlined;
      case 'securities':
        return Icons.trending_up_rounded;
      case 'deposit':
        return Icons.savings_outlined;
      case 'vehicle':
        return Icons.directions_car_filled_outlined;
      case 'crypto':
        return Icons.currency_bitcoin_rounded;
      default:
        return null;
    }
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppTheme.textMuted,
              fontWeight: FontWeight.w500,
            ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? AppTheme.cyan500.withOpacity(0.15)
        : AppTheme.navy800.withOpacity(0.4);
    final border = selected ? AppTheme.cyan400 : AppTheme.navy700;
    final fg = selected ? AppTheme.textOnDark : AppTheme.textMuted;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
