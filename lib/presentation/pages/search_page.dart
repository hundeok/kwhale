// lib/presentation/pages/search_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart'; // kwSearchProvider
import '../../core/common/kw_types.dart'; // SearchResult, SearchHit 등
import '../../shared/theme/app_theme.dart';

// 시트들
import '../sheets/person_quick_sheet.dart';
import '../sheets/asset_detail_sheet.dart';
import '../sheets/filing_detail_sheet.dart';
import '../sheets/filter_sheet.dart';

// ✅ 풀페이지
import 'person_detail_page.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final TextEditingController _ctrl = TextEditingController();
  String _query = '';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _runSearch() {
    final q = _ctrl.text.trim();
    if (q.isEmpty) return;

    // ✅ family provider는 파라미터만 바꿔도 재빌드됨 → invalidate 불필요
    setState(() {
      _query = q;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    // ✅ query 없을 때는 provider 안 부름
    final AsyncValue<SearchResult>? asyncResult =
        _query.isEmpty ? null : ref.watch(kwSearchProvider(_query));

    return Scaffold(
      backgroundColor: t.scaffoldBackgroundColor,
      body: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              color: AppTheme.navy900,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(20),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: SafeArea(
              bottom: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.navy800,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppTheme.navy700,
                          width: 1,
                        ),
                      ),
                      child: const Icon(
                        Icons.arrow_back,
                        size: 18,
                        color: AppTheme.textOnDark,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppTheme.navy800,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.navy700,
                          width: 1,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.search,
                            size: 18,
                            color: AppTheme.textMuted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _ctrl,
                              autofocus: true,
                              style: t.textTheme.bodyMedium?.copyWith(
                                color: AppTheme.textOnDark,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: '이름 / 기관 / 자산 / 종목명…',
                                hintStyle: t.textTheme.bodyMedium?.copyWith(
                                  color: AppTheme.textMuted,
                                ),
                                border: InputBorder.none,
                              ),
                              onChanged: (v) {
                                // ✅ 타이핑 중엔 살짝 디바운스
                                _debounce?.cancel();
                                _debounce = Timer(
                                  const Duration(milliseconds: 140),
                                  _runSearch,
                                );
                              },
                              onSubmitted: (_) => _runSearch(),
                              textInputAction: TextInputAction.search,
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _runSearch,
                            child: Text(
                              '검색',
                              style: t.textTheme.labelSmall?.copyWith(
                                color: AppTheme.cyan400,
                                fontWeight: FontWeight.w600,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // 필요하면 필터 버튼 여기 추가
                ],
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: _buildResultsBody(context, t, asyncResult),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsBody(
    BuildContext context,
    ThemeData t,
    AsyncValue<SearchResult>? asyncResult,
  ) {
    if (asyncResult == null) {
      return Center(
        child: Text(
          '검색어를 입력하세요',
          style: t.textTheme.bodySmall?.copyWith(
            color: AppTheme.textMuted,
          ),
        ),
      );
    }

    return asyncResult.when(
      data: (r) {
        final peopleHits = r.persons;
        final assetHits = r.assets;
        final holdingHits = r.holdings;

        final totalCount =
            peopleHits.length + assetHits.length + holdingHits.length;

        if (totalCount == 0) {
          return Center(
            child: Text(
              '검색 결과가 없습니다',
              style: t.textTheme.bodySmall?.copyWith(
                color: AppTheme.textMuted,
              ),
            ),
          );
        }

        return ListView(
          children: [
            Text(
              'Results ($totalCount)',
              style: t.textTheme.bodySmall?.copyWith(
                color: AppTheme.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 12),
            if (peopleHits.isNotEmpty) ...[
              Text(
                '인물',
                style: t.textTheme.labelSmall?.copyWith(
                  color: AppTheme.textMuted,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              ...peopleHits.map<Widget>(
                (hit) => _PersonResultRow(
                  id: hit.id,
                  title: hit.title,
                  subtitle: hit.subtitle,
                ),
              ),
              const SizedBox(height: 20),
            ],
            if (assetHits.isNotEmpty) ...[
              Text(
                '자산',
                style: t.textTheme.labelSmall?.copyWith(
                  color: AppTheme.textMuted,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              ...assetHits.map<Widget>(
                (hit) => _AssetResultRow(
                  id: hit.id,
                  title: hit.title,
                  subtitle: hit.subtitle,
                ),
              ),
              const SizedBox(height: 20),
            ],
            if (holdingHits.isNotEmpty) ...[
              Text(
                '보유내역',
                style: t.textTheme.labelSmall?.copyWith(
                  color: AppTheme.textMuted,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              ...holdingHits.map<Widget>(
                (hit) => _HoldingResultRow(
                  assetId: hit.assetId,
                  personId: hit.personId,
                  title: hit.title,
                  subtitle: hit.subtitle,
                ),
              ),
              const SizedBox(height: 20),
            ],
          ],
        );
      },
      loading: () => const LinearProgressIndicator(
        minHeight: 4,
        color: AppTheme.cyan400,
        backgroundColor: AppTheme.navy700,
      ),
      error: (e, st) => Center(
        child: _ErrorChip(
          text: 'Search error: $e',
        ),
      ),
    );
  }
}

class _PersonResultRow extends StatelessWidget {
  const _PersonResultRow({
    required this.id,
    required this.title,
    required this.subtitle,
  });

  final String id;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        showPersonQuickSheet(
          context,
          personId: id,
          onViewFull: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => PersonDetailPage(personId: id),
              ),
            );
          },
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '👤',
              style: t.textTheme.bodyMedium?.copyWith(
                fontSize: 16,
                height: 1.2,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: RichText(
                text: TextSpan(
                  style: t.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textOnDark,
                    height: 1.3,
                  ),
                  children: [
                    TextSpan(
                      text: '$title\n',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextSpan(
                      text: subtitle,
                      style: TextStyle(
                        color: AppTheme.textMuted,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AssetResultRow extends StatelessWidget {
  const _AssetResultRow({
    required this.id,
    required this.title,
    required this.subtitle,
  });

  final String id;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        showAssetDetailSheet(
          context,
          assetId: id,
          onViewOwners: () {},
          onViewFilings: () {},
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '🏢',
              style: t.textTheme.bodyMedium?.copyWith(
                fontSize: 16,
                height: 1.2,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: RichText(
                text: TextSpan(
                  style: t.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textOnDark,
                    height: 1.3,
                  ),
                  children: [
                    TextSpan(
                      text: '$title\n',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextSpan(
                      text: subtitle,
                      style: TextStyle(
                        color: AppTheme.textMuted,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HoldingResultRow extends StatelessWidget {
  const _HoldingResultRow({
    required this.assetId,
    required this.personId,
    required this.title,
    required this.subtitle,
  });

  final String assetId;
  final String personId;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        if (assetId.isNotEmpty) {
          showAssetDetailSheet(
            context,
            assetId: assetId,
            onViewOwners: () {},
            onViewFilings: () {},
          );
        } else if (personId.isNotEmpty) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PersonDetailPage(personId: personId),
            ),
          );
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '💼',
              style: t.textTheme.bodyMedium?.copyWith(
                fontSize: 16,
                height: 1.2,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: RichText(
                text: TextSpan(
                  style: t.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textOnDark,
                    height: 1.3,
                  ),
                  children: [
                    TextSpan(
                      text: '$title\n',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextSpan(
                      text: subtitle,
                      style: TextStyle(
                        color: AppTheme.textMuted,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorChip extends StatelessWidget {
  const _ErrorChip({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.red.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppTheme.red,
              fontWeight: FontWeight.w500,
            ),
      ),
    );
  }
}
