// lib/presentation/pages/filing_archive_page.dart
//
// 🔥 얼티메이텀 레벨 Filing Archive
// - 지금 있는 프로바이더만 150% 활용해서 구성
// - kwAllFilingsProvider: 전체 신고서 목록 (stub + rich 섞여있다고 가정)
// - kwPersonSnapshotProvider(personId): 행마다 "사람 이름"을 나중에 수분양(lazy hydrate)
// - kwFilingDetailProvider(filingId): 타일 탭했을 때 상세로 확장 가능 (시트/페이지로 연결)
// - 페이지단에서만 하는 건 "UI 상태(year, query) 보관"뿐, 나머진 전부 provider가 준 데이터만 씀
//
// 핵심 아이디어
// 1) 서버/로컬이 주는 원시 리스트는 그대로 받아서 → 공통 VM(_FilingRowVM)으로 1번만 변환
// 2) 연도목록, 검색, 연도필터, 정렬, 그룹핑 전부 "메모리 상에서" 하고, 빌드마다 중복계산 안되게 변수 캐시
// 3) 사람이름 없는 stub 도 일단 보여주고, 행 단에서 kwPersonSnapshotProvider(...)를 다시 watch 해서 채워넣기
// 4) 연도 섹션도 스크롤 최적화(ListView.builder) 구조 그대로 유지
//
// ⚠️ 주의
// - 여기서는 실제 시트(showKWFilingDetailSheet) 호출 안 함. 네가 쓰던 시트 함수 있으면 onTap에다 꽂아.
// - 금액(amount) 필드는 raw 에 없으니 0 처리

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart'; // kwAllFilingsProvider, kwPersonSnapshotProvider, kwFilingDetailProvider
import '../../domain/entities/filing.dart'; // Filing, FilingStub
import '../../shared/theme/app_theme.dart';
import '../../shared/utils/amount_formatter.dart';

class FilingArchivePage extends ConsumerStatefulWidget {
  const FilingArchivePage({super.key});

  @override
  ConsumerState<FilingArchivePage> createState() => _FilingArchivePageState();
}

class _FilingArchivePageState extends ConsumerState<FilingArchivePage> {
  final _searchCtrl = TextEditingController();
  String _selectedYear = '전체';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asyncFilings = ref.watch(kwAllFilingsProvider);
    final t = Theme.of(context);

    return Scaffold(
      backgroundColor: AppTheme.navy900,
      appBar: AppBar(
        backgroundColor: AppTheme.navy900,
        elevation: 0,
        titleSpacing: 0,
        title: Text(
          '신고서 아카이브',
          style: t.textTheme.titleMedium?.copyWith(
            color: AppTheme.textOnDark,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: asyncFilings.when(
        loading: () => const _LoadingView(),
        error: (e, st) => _ErrorView(message: e.toString()),
        data: (rawList) {
          // 1) 공통 VM으로 1차 변환
          final baseRows = rawList.map<_FilingRowVM>(_toRowVM).toList();

          // 2) 연도 목록 추출
          final years = _extractYears(baseRows);

          // 3) 필터 + 검색 적용
          final filtered = _applyFilterAndSearch(
            rows: baseRows,
            year: _selectedYear,
            query: _searchCtrl.text.trim(),
          );

          // 4) 연도별 그룹
          final grouped = _groupByYear(filtered);

          return Column(
            children: [
              _HeaderBar(
                total: filtered.length,
                years: years,
                selectedYear: _selectedYear,
                controller: _searchCtrl,
                onYearSelected: (y) {
                  setState(() => _selectedYear = y);
                },
                onSearch: () {
                  setState(() {});
                },
              ),
              Expanded(
                child: grouped.isEmpty
                    ? const _EmptyView()
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        itemCount: grouped.length,
                        itemBuilder: (context, index) {
                          final year = grouped.keys.elementAt(index);
                          final items = grouped[year]!;
                          return _YearSection(
                            year: year,
                            filings: items,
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

  // ─────────────────────────────
  // 공통 VM 변환
  // ─────────────────────────────
  _FilingRowVM _toRowVM(Object o) {
    // FilingStub → VM
    if (o is FilingStub) {
      final yearKey = o.periodKey ??
          FilingStub.makePeriodKey(o.registeredDate, withMonth: false);
      return _FilingRowVM(
        id: o.id,
        title: '공직자 재산신고서',
        personId: o.personId,
        personName: '', // lazy hydrate
        orgName: '',
        year: yearKey,
        dateIso: o.registeredDate.toUtc().toIso8601String(),
        amount: 0,
      );
    }

    // rich Filing → VM
    if (o is Filing) {
      final yearKey = o.periodKey ?? FilingStub.makePeriodKey(o.publishedAt);
      final personId = o.personIds.isNotEmpty ? o.personIds.first : '';
      return _FilingRowVM(
        id: o.id,
        title: o.title.isNotEmpty ? o.title : '공직자 재산신고서',
        personId: personId,
        personName: '', // lazy hydrate
        orgName: o.source,
        year: yearKey,
        dateIso: o.publishedAt.toUtc().toIso8601String(),
        amount: 0,
      );
    }

    // 알 수 없는 타입 → 최소
    return _FilingRowVM(
      id: 'unknown',
      title: '신고서',
      personId: '',
      personName: '',
      orgName: '',
      year: '기타',
      dateIso: '',
      amount: 0,
    );
  }

  // ─────────────────────────────
  // 연도 + 검색 필터
  // ─────────────────────────────
  List<_FilingRowVM> _applyFilterAndSearch({
    required List<_FilingRowVM> rows,
    required String year,
    required String query,
  }) {
    var list = rows;

    // 연도 필터
    if (year != '전체') {
      list = list.where((r) => r.year == year).toList();
    }

    // 검색
    if (query.isNotEmpty) {
      final q = query.toLowerCase();
      list = list.where((r) {
        return r.title.toLowerCase().contains(q) ||
            r.personName.toLowerCase().contains(q) ||
            r.orgName.toLowerCase().contains(q) ||
            r.personId.toLowerCase().contains(q);
      }).toList();
    }

    // 최신순 정렬
    list.sort((a, b) {
      // 1) 연도 우선
      if (a.year != b.year) {
        if (a.year == '기타') return 1;
        if (b.year == '기타') return -1;
        return b.year.compareTo(a.year);
      }
      // 2) 날짜
      return b.dateIso.compareTo(a.dateIso);
    });

    return list;
  }

  // ─────────────────────────────
  // 연도별 그룹
  // ─────────────────────────────
  Map<String, List<_FilingRowVM>> _groupByYear(List<_FilingRowVM> list) {
    final map = <String, List<_FilingRowVM>>{};
    for (final f in list) {
      final key = f.year.isNotEmpty ? f.year : '기타';
      map.putIfAbsent(key, () => []);
      map[key]!.add(f);
    }

    // 키 정렬
    final sortedKeys = map.keys.toList()
      ..sort((a, b) {
        if (a == '기타') return 1;
        if (b == '기타') return -1;
        return b.compareTo(a);
      });

    final result = <String, List<_FilingRowVM>>{};
    for (final k in sortedKeys) {
      result[k] = map[k]!;
    }
    return result;
  }

  // ─────────────────────────────
  // 연도 목록
  // ─────────────────────────────
  List<String> _extractYears(List<_FilingRowVM> rows) {
    final set = <String>{};
    for (final r in rows) {
      if (r.year.isNotEmpty) {
        set.add(r.year);
      }
    }
    final list = set.toList()
      ..sort((a, b) {
        if (a == '기타') return 1;
        if (b == '기타') return -1;
        return b.compareTo(a);
      });
    return ['전체', ...list];
  }
}

// ─────────────────────────────────────────────
// 내부 공통 VM
// ─────────────────────────────────────────────
class _FilingRowVM {
  final String id;
  final String title;
  final String personId;
  final String personName; // hydrate 전엔 빈 문자열
  final String orgName;
  final String year; // "2025" / "2024" / "기타"
  final String dateIso;
  final num amount;

  const _FilingRowVM({
    required this.id,
    required this.title,
    required this.personId,
    required this.personName,
    required this.orgName,
    required this.year,
    required this.dateIso,
    required this.amount,
  });

  _FilingRowVM copyWith({
    String? personName,
  }) {
    return _FilingRowVM(
      id: id,
      title: title,
      personId: personId,
      personName: personName ?? this.personName,
      orgName: orgName,
      year: year,
      dateIso: dateIso,
      amount: amount,
    );
  }
}

// ─────────────────────────────────────────────
// 헤더 영역
// ─────────────────────────────────────────────
class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.total,
    required this.years,
    required this.selectedYear,
    required this.controller,
    required this.onYearSelected,
    required this.onSearch,
  });

  final int total;
  final List<String> years;
  final String selectedYear;
  final TextEditingController controller;
  final ValueChanged<String> onYearSelected;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      color: AppTheme.navy900,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '총 $total건',
            style: t.textTheme.bodySmall?.copyWith(
              color: AppTheme.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: years.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final y = years[index];
                final isSel = y == selectedYear;
                return GestureDetector(
                  onTap: () => onYearSelected(y),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: isSel
                          ? AppTheme.cyan400.withOpacity(0.18)
                          : AppTheme.navy800,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSel
                            ? AppTheme.cyan400.withOpacity(0.6)
                            : AppTheme.navy700,
                        width: 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      y,
                      style: t.textTheme.bodySmall?.copyWith(
                            color: AppTheme.textOnDark,
                            fontWeight:
                                isSel ? FontWeight.w600 : FontWeight.w400,
                          ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: controller,
            style: t.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textOnDark,
            ),
            decoration: InputDecoration(
              hintText: '이름 / 기관 / 신고서 제목…',
              hintStyle: t.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textMuted,
              ),
              prefixIcon: const Icon(Icons.search, color: AppTheme.textMuted),
              suffixIcon: controller.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close,
                          size: 18, color: AppTheme.textMuted),
                      onPressed: () {
                        controller.clear();
                        onSearch();
                      },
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
            onSubmitted: (_) => onSearch(),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// 연도 섹션
// ─────────────────────────────────────────────
class _YearSection extends StatelessWidget {
  const _YearSection({
    required this.year,
    required this.filings,
  });

  final String year;
  final List<_FilingRowVM> filings;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 헤더
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '$year 신고서 (${filings.length}건)',
            style: t.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.textOnDark,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
        // 리스트
        ...filings.map(
          (f) => _FilingTile(vm: f),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

// ─────────────────────────────────────────────
// 신고서 타일 (행 단에서 person hydrate)
// ─────────────────────────────────────────────
class _FilingTile extends ConsumerWidget {
  const _FilingTile({required this.vm});

  final _FilingRowVM vm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);

    // 행 단에서 사람 정보 없으면 가져와본다 (lazy)
    final hasPersonName = vm.personName.isNotEmpty;
    final personAsync = !hasPersonName && vm.personId.isNotEmpty
        ? ref.watch(kwPersonSnapshotProvider(vm.personId))
        : const AsyncValue.data(null);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.navy700, width: 1),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        title: Text(
          vm.title,
          style: t.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textOnDark,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 사람 이름
            personAsync.when(
              data: (snap) {
                final personLabel = hasPersonName
                    ? vm.personName
                    : (snap?.name ?? '');
                if (personLabel.isEmpty) return const SizedBox.shrink();
                return Text(
                  personLabel,
                  style: t.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textMuted.withOpacity(0.9),
                        height: 1.25,
                      ),
                );
              },
              loading: () => Text(
                '인물 불러오는 중…',
                style: t.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted.withOpacity(0.5),
                    ),
              ),
              error: (e, st) => const SizedBox.shrink(),
            ),
            // 기관/출처
            if (vm.orgName.isNotEmpty)
              Text(
                vm.orgName,
                style: t.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted,
                      height: 1.25,
                    ),
              ),
            // 날짜
            if (vm.dateIso.isNotEmpty)
              Text(
                vm.dateIso,
                style: t.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted,
                      height: 1.25,
                    ),
              ),
          ],
        ),
        trailing: vm.amount > 0
            ? Text(
                AmountFormatter.formatWonCompact(vm.amount),
                style: t.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textOnDark,
                      fontWeight: FontWeight.w600,
                    ),
              )
            : null,
        onTap: () {
          // 여기서 바로 디테일 프로바이더까지 물릴 수 있음
          // final detail = ref.read(kwFilingDetailProvider(vm.id));
          // showKWFilingDetailSheet(context, vm.id);
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────
// 상태별 뷰
// ─────────────────────────────────────────────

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

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Text(
        '해당 조건의 신고서가 없습니다.',
        style: t.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textMuted,
            ),
      ),
    );
  }
}
