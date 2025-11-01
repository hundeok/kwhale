// lib/domain/usecases/search_usecases.dart
//
// 전역 검색 유즈케이스
//
// 목적:
// - 사람 / 자산 / holding(종목명 등)을 부분일치로 찾는다.
// - 결과는 SearchResult(persons[], assets[], holdings[])로 분리돼 온다.
// - 뷰모델/위젯에서는 Repo를 몰라도 되고 이 유즈케이스만 DI 받아서 call(...) 하면 끝.
//
// 여기서 하는 일:
// 1) 입력 문자열 정규화 (trim, 중간 공백 정리 정도)
// 2) 빈 문자열 or 너무 짧은 문자열 방어
// 3) 나중에 추천 키워드 로깅 / A/B 실험 / 최근검색어 저장 같은 거 껴넣을 자리 확보
//
// by dorabang 🐸

import '../repositories/kw_repository.dart';
import '../../core/common/kw_types.dart';

/// 전역 검색
///
/// 사용 예:
/// ```dart
/// final result = await searchUseCase('강남 아파트');
/// // result.persons ...
/// // result.assets ...
/// // result.holdings ...
/// ```
///
/// [limitPerSection]은 섹션별 상한 (기본 30).
class SearchGlobalUseCase {
  final KWRepository _repo;

  const SearchGlobalUseCase(this._repo);

  Future<SearchResult> call(
    String query, {
    int limitPerSection = 30,
  }) async {
    // 1) 입력 정규화
    //    - 앞뒤 공백 제거
    //    - 중간에 \n, \t 들어와도 한 칸으로
    final q = query
        .replaceAll('\n', ' ')
        .replaceAll('\t', ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');

    // 2) 빈 검색어면 바로 빈 결과
    if (q.isEmpty) {
      return const SearchResult(
        persons: [],
        assets: [],
        holdings: [],
      );
    }

    // 3) 너무 짧은 검색어(1글자) 방어
    //    → 이건 네 정책에 따라 바꿔라.
    //    지금은 1글자는 그냥 빈 결과 돌리고,
    //    2글자 이상부터 실제 검색 태운다.
    if (q.length < 2) {
      return const SearchResult(
        persons: [],
        assets: [],
        holdings: [],
      );
    }

    // 4) 실제 검색
    return _repo.search(
      q,
      limitPerSection: limitPerSection,
    );
  }
}
