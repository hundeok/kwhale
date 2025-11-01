// lib/presentation/pages/person_list_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart';
import '../../shared/theme/app_theme.dart';

import '../sheets/person_quick_sheet.dart'; // 있으면 사용, 없으면 이 줄은 나중에 주석
import 'person_detail_page.dart'; // 우리가 곧 만들(었)던 풀페이지 상세

/// 사람 전용 목록/검색 페이지
/// - 이름 / 기관 / 직함 으로 필터
/// - 검색어는 global search(kwSearchProvider)로부터 가져오되,
///   여기서는 persons만 뽑아서 보여준다.
/// - 모바일 기준 UI
class PersonListPage extends ConsumerStatefulWidget {
  const PersonListPage({super.key});

  @override
  ConsumerState<PersonListPage> createState() => _PersonListPageState();
}

class _PersonListPageState extends ConsumerState<PersonListPage> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _orgFilter = '전체';
  String _titleFilter = '전체';

  // 실제로는 서버에서 내려오는 기관/직함 목록을 써야 하지만
  // 지금은 화면 먼저 열어보는 단계니까 하드코어 목록으로 시작
  static const _orgOptions = <String>[
    '전체',
    '정부',
    '지자체',
    '공기업',
    '교육',
    '기타',
  ];

  static const _titleOptions = <String>[
    '전체',
    '장관',
    '차관',
    '국장',
    '의원',
    '기타',
  ];

  void _runSearch() {
    final q = _searchCtrl.text.trim();
    setState(() {
      _query = q;
    });
    if (q.isNotEmpty) {
      // family니까 파라미터 포함해서 invalidate
      ref.invalidate(kwSearchProvider(q));
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    // 검색어가 비었으면 아직 안 찾은 상태로 본다
    final asyncResult =
        _query.isEmpty ? null : ref.watch(kwSearchProvider(_query));

    return Scaffold(
      backgroundColor: AppTheme.navy900,
      appBar: AppBar(
        backgroundColor: AppTheme.navy900,
        title: const Text(
          '인물 목록',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        elevation: 0,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // 1) 검색바
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: _SearchBar(
                controller: _searchCtrl,
                onSubmitted: (_) => _runSearch(),
                onTapSearch: _runSearch,
              ),
            ),
            // 2) 필터칩 (기관 / 직함)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: _FilterDropdown(
                      label: '기관',
                      value: _orgFilter,
                      items: _orgOptions,
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _orgFilter = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _FilterDropdown(
                      label: '직함',
                      value: _titleFilter,
                      items: _titleOptions,
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _titleFilter = v);
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            // 3) 결과 리스트
            Expanded(
              child: _query.isEmpty
                  ? const _EmptyHint()
                  : asyncResult!.when(
                      data: (r) {
                        // 여기서 persons만 뽑는다
                        final rawPersons = r.persons;

                        // 클라이언트 필터 적용
                        final filtered = rawPersons.where((p) {
                          final orgOk = _orgFilter == '전체'
                              ? true
                              : (p.subtitle.contains(_orgFilter));
                          final titleOk = _titleFilter == '전체'
                              ? true
                              : (p.subtitle.contains(_titleFilter) ||
                                  p.title.contains(_titleFilter));
                          return orgOk && titleOk;
                        }).toList();

                        if (filtered.isEmpty) {
                          return const _EmptyState(
                            message: '검색 결과에 일치하는 인물이 없습니다.\n필터를 바꾸거나 다른 키워드로 시도해보세요.',
                          );
                        }

                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final person = filtered[idx];
                            return _PersonTile(
                              emoji: '👤',
                              title: person.title,
                              subtitle: person.subtitle,
                              onTap: () {
                                // 1차: 풀페이지로 바로
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => PersonDetailPage(
                                      personId: person.id, // SearchHit에 id 있다고 가정
                                    ),
                                  ),
                                );

                                // 만약 모달로 보고 싶으면 showPersonQuickSheet(...) 호출
                                // showPersonQuickSheet(context, person.id);
                              },
                            );
                          },
                        );
                      },
                      loading: () => const Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.cyan400,
                        ),
                      ),
                      error: (e, st) => _ErrorState(message: e.toString()),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────
/// 검색바 컴포넌트
/// ─────────────────────────────────────────────
class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.onSubmitted,
    required this.onTapSearch,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onTapSearch;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return TextField(
      controller: controller,
      style: t.textTheme.bodyMedium?.copyWith(color: AppTheme.textOnDark),
      decoration: InputDecoration(
        hintText: '이름 / 기관 / 직함으로 검색',
        hintStyle: t.textTheme.bodyMedium?.copyWith(color: AppTheme.textMuted),
        filled: true,
        fillColor: AppTheme.navy800,
        prefixIcon: const Icon(Icons.search, color: AppTheme.textMuted),
        suffixIcon: IconButton(
          icon: const Icon(Icons.arrow_forward_rounded, color: AppTheme.cyan500),
          onPressed: onTapSearch,
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppTheme.navy700, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppTheme.cyan500, width: 1),
        ),
      ),
      textInputAction: TextInputAction.search,
      onSubmitted: onSubmitted,
    );
  }
}

/// ─────────────────────────────────────────────
/// 드롭다운 필터
/// ─────────────────────────────────────────────
class _FilterDropdown extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<String> items;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: t.textTheme.bodySmall?.copyWith(
            color: AppTheme.textMuted,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppTheme.navy800,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.navy700, width: 1),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              iconEnabledColor: AppTheme.textMuted,
              dropdownColor: AppTheme.navy800,
              items: items
                  .map(
                    (e) => DropdownMenuItem<String>(
                      value: e,
                      child: Text(
                        e,
                        style: t.textTheme.bodyMedium?.copyWith(
                          color: AppTheme.textOnDark,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}

/// ─────────────────────────────────────────────
/// 사람 리스트 타일
/// ─────────────────────────────────────────────
class _PersonTile extends StatelessWidget {
  const _PersonTile({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String emoji;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.navy800,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.navy700, width: 1),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            Text(
              emoji,
              style: t.textTheme.headlineSmall?.copyWith(
                height: 1,
              ),
            ),
            const SizedBox(width: 10),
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
                      style: const TextStyle(fontWeight: FontWeight.w600),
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
            const Icon(
              Icons.chevron_right,
              color: AppTheme.textMuted,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────
/// 검색 전 안내
/// ─────────────────────────────────────────────
class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Text(
          '이름이나 기관을 입력해서 인물을 찾아보세요.',
          textAlign: TextAlign.center,
          style: t.textTheme.bodyMedium?.copyWith(
            color: AppTheme.textMuted,
          ),
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────
/// 빈 결과
/// ─────────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: t.textTheme.bodyMedium?.copyWith(
            color: AppTheme.textMuted,
          ),
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────
/// 에러 상태
/// ─────────────────────────────────────────────
class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Text(
          '에러가 발생했어요.\n$message',
          textAlign: TextAlign.center,
          style: t.textTheme.bodyMedium?.copyWith(
            color: AppTheme.red,
          ),
        ),
      ),
    );
  }
}
