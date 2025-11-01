// lib/domain/usecases/load_top_holdings_section_usecase.dart

import '../repositories/kw_repository.dart';
import '../../core/common/kw_types.dart';

/// 특정 자산 타입(예: "stock", "building", "land", "crypto" ...)에 대한
/// 상위 랭킹 섹션 데이터를 가져오는 유즈케이스.
///
/// 이 유즈케이스는 presentation(ViewModel/UI)이
/// 로컬 인덱스 구조나 Hive 스키마를 몰라도 되게 해주는 파사드다.
///
/// 역할:
/// - KWRepository.loadTopHoldingsSection() 호출
/// - (앞단에서 필요하면) 방어값/후처리/정렬 규칙을 통일해서 리턴
///
/// UI는 반환된 TopHoldingsSectionVM만 보면 된다.
class LoadTopHoldingsSectionUseCase {
  final KWRepository _repo;

  const LoadTopHoldingsSectionUseCase(this._repo);

  /// [assetType]
  ///   예: "stock", "building", "land", "crypto", ...
  ///
  /// [limit]
  ///   몇 위까지 자를지. 기본 100.
  ///
  /// 반환:
  ///   TopHoldingsSectionVM(
  ///     assetType: "stock",
  ///     items: [
  ///       {
  ///         'label': '삼성전자',
  ///         'holders': 123,
  ///         'totalValuation': 999999999,
  ///       },
  ///       ...
  ///     ]
  ///   )
  ///
  /// 보너스 처리:
  /// - repo에서 빈값/쓰레기 들어오더라도 여기서 최소 방어.
  /// - totalValuation 내림차순 정렬 보장 (repo도 이미 정렬하지만
  ///   혹시 바뀌어도 UI는 항상 같은 규칙으로 받는다).
  Future<TopHoldingsSectionVM> call({
    required String assetType,
    int limit = 100,
  }) async {
    final rawSection = await _repo.loadTopHoldingsSection(
      assetType: assetType,
      limit: limit,
    );

    // 안전 정렬 + 클린업
    final cleanedItems = List<Map<String, dynamic>>.from(rawSection.items)
      ..sort(
        (a, b) {
          final av = (a['totalValuation'] is num)
              ? (a['totalValuation'] as num).toInt()
              : int.tryParse('${a['totalValuation']}') ?? 0;

          final bv = (b['totalValuation'] is num)
              ? (b['totalValuation'] as num).toInt()
              : int.tryParse('${b['totalValuation']}') ?? 0;

          // 내림차순
          return bv.compareTo(av);
        },
      );

    // 방어적으로 limit 한 번 더 적용 (repo도 자르지만 double safety)
    final limitedItems = cleanedItems.take(limit).toList(growable: false);

    return TopHoldingsSectionVM(
      assetType: rawSection.assetType,
      items: limitedItems,
    );
  }
}
