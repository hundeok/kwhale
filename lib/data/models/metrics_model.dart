// lib/data/models/metrics_model.dart
//
// DashboardSnapshotVM → 화면에서 바로 쓸 수 있는 presenter/bundle 로
// 변환하는 계층.
//
// 이 계층의 원칙:
//  - UI가 접근할 때는 전부 "문자열"로 끝난 상태여야 한다.
//    (KRW compact, %, 날짜라벨 등)
//  - 스냅샷이 키를 조금 다르게 내려도 (ex. digitalAssets → averageDigitalAssetsValuation)
//    여기서 최대한 흡수해서 화면은 안 깨지게 한다.
//  - 새 필드가 들어와도 여기가 중간 어댑터 역할만 하면
//    core/common/kw_types.dart 는 안 건드려도 됨.

import '../../core/common/kw_types.dart';
import '../../shared/utils/amount_formatter.dart';

// 기대되는 타입들:
// - DashboardSnapshotVM
// - VehicleStatsVM
// - TopHoldingsSectionVM
//
// DashboardSnapshotVM {
//   DateTime? exportDate
//   int totalPersons
//   Map<String, dynamic> overviewCards
//   Map<String, dynamic> averagesCards
//   List<Map<String, dynamic>> assetComposition
//   List<Map<String, dynamic>> topAssetRankings
//   VehicleStatsVM vehicleStats
// }
//
// VehicleStatsVM {
//   int totalVehicles
//   int totalOwners
//   double avgVehiclesPerOwner
//   int avgCarValue
//   String maxHolderName
//   int maxHolderCount
//   String maxHolderOrgTitle
//   Map<String, dynamic> mostExpensiveCar // { ownerName, valueKRW, desc }
// }
//
// TopHoldingsSectionVM {
//   String assetType
//   List<Map<String, dynamic>> items // [{label, holders, totalValuation}, ...]
// }

// ─────────────────────────────────────────────
// OVERVIEW PAGE용 모델들
// ─────────────────────────────────────────────

/// 화면 전체에 필요한 데이터를 한 번에 묶어서 내보내기 위한
/// 프레젠테이션용 aggregate 모델.
///
/// OverviewPage build()에서
///   final bundle = OverviewPresentationBundle.fromSnapshot(vm);
/// 이런 식으로 한 번만 만들고
/// 위젯들은 bundle 안에 있는 서브모델들만 읽어 쓴다.
class OverviewPresentationBundle {
  final HeaderInfo header;
  final OverviewMetricsModel metrics;
  final List<AssetCompositionRowModel> compositionRows;
  final List<TopRankingRowModel> rankingRows;
  final VehicleStatsPresenter vehicleStats;

  OverviewPresentationBundle({
    required this.header,
    required this.metrics,
    required this.compositionRows,
    required this.rankingRows,
    required this.vehicleStats,
  });

  /// DashboardSnapshotVM 전체에서 우리가 쓰는 모든 파생 데이터를 계산
  factory OverviewPresentationBundle.fromSnapshot(DashboardSnapshotVM vm) {
    return OverviewPresentationBundle(
      header: HeaderInfo.fromSnapshot(vm),
      metrics: OverviewMetricsModel.fromSnapshot(vm),
      compositionRows: AssetCompositionRowModel.listFromSnapshot(vm),
      rankingRows: TopRankingRowModel.listFromSnapshot(vm),
      vehicleStats: VehicleStatsPresenter.fromVehicleStats(vm.vehicleStats),
    );
  }
}

/// 상단 헤더(Overview / 기준 YYYY-MM-DD)에서 쓸 정보 전용
class HeaderInfo {
  final String titleText;     // "Overview"
  final String dateLabelText; // "기준 2025-03-28" 같은거, 없으면 ''

  HeaderInfo({
    required this.titleText,
    required this.dateLabelText,
  });

  factory HeaderInfo.fromSnapshot(DashboardSnapshotVM vm) {
    final dt = vm.exportDate;
    final dateLabel = (dt == null)
        ? ''
        : '기준 '
            '${dt.year.toString().padLeft(4, '0')}-'
            '${dt.month.toString().padLeft(2, '0')}-'
            '${dt.day.toString().padLeft(2, '0')}';

    return HeaderInfo(
      titleText: 'Overview',
      dateLabelText: dateLabel,
    );
  }
}

/// 상단 KPI 카드 그리드용 모델 묶음.
///  - 순자산 총액
///  - 1인 평균 순자산
///  - 인원 수
///  - 부동산 총액
///  - 증권 총액
///  - 디지털자산 총액
///  - 기타(동산+기타) 총액
class OverviewMetricsModel {
  final String netWorthText;        // 전체 순자산 총액 (compact 원화)
  final String avgNetWorthText;     // 1인 평균 순자산 (compact 원화)
  final String participantsText;    // 인원 수 (명)
  final String realEstateText;      // 부동산 총액
  final String securitiesText;      // 증권 총액
  final String cryptoText;          // 디지털자산 총액
  final String otherText;           // 기타(동산+기타) 총액

  OverviewMetricsModel({
    required this.netWorthText,
    required this.avgNetWorthText,
    required this.participantsText,
    required this.realEstateText,
    required this.securitiesText,
    required this.cryptoText,
    required this.otherText,
  });

  factory OverviewMetricsModel.fromSnapshot(DashboardSnapshotVM vm) {
    final totalPersons = vm.totalPersons;

    // 순자산 총액 (이름이 좀 다르게 올 수 있음)
    final netValuationNum = _asNum(
      vm.overviewCards['netValuation'] ??
          vm.overviewCards['netWorthTotal'] ??
          vm.overviewCards['totalNetWorth'],
    );

    final netWorthText = (netValuationNum == null)
        ? '-'
        : AmountFormatter.formatWonCompact(netValuationNum.toDouble());

    // 1인 평균 순자산: netValuation / totalPersons
    final avgNetWorthText = (netValuationNum == null || totalPersons == 0)
        ? '-'
        : AmountFormatter.formatWonCompact(
            (netValuationNum / totalPersons).toDouble(),
          );

    // 인원 수
    final participantsText = totalPersons.toString();

    // 평균값 * 인원수 = 총합
    num _sumFromAvgOrFallback({
      required String avgKey,
      String? overviewFallbackKey,
    }) {
      // 1) averagesCards
      final avgVal = _asNum(vm.averagesCards[avgKey]);
      if (avgVal != null) return avgVal * totalPersons;

      // 2) overview에 "total"로 들어온 경우
      if (overviewFallbackKey != null) {
        final ov = _asNum(vm.overviewCards[overviewFallbackKey]);
        if (ov != null) return ov;
      }
      return 0;
    }

    // 각 자산군
    final realEstateTotal = _sumFromAvgOrFallback(
      avgKey: 'averageRealEstateValuation',
      overviewFallbackKey: 'realEstateTotal',
    );

    final securitiesTotal = _sumFromAvgOrFallback(
      avgKey: 'averageSecuritiesValuation',
      overviewFallbackKey: 'securitiesTotal', // ✅ repo 키와 일치
    );

    // 디지털자산은 좀 더 빡세게: avg → overview → assetComposition
    num cryptoTotal = _sumFromAvgOrFallback(
      avgKey: 'averageDigitalAssetsValuation',
      overviewFallbackKey: 'digitalAssetsTotal', // ✅ repo 키와 일치
    );
    if (cryptoTotal == 0) {
      // assetComposition 에서 type 으로 추출
      cryptoTotal = _pickTotalFromComposition(
        vm.assetComposition,
        candidates: const [
          '디지털자산',
          '디지털',
          'crypto',
          'digital',
          'digitalassets', // ✅ lower
          'digitalAssets', // ✅ 카멜 (repo 실제 type을 대비)
        ],
      );
    }

    // 기타(동산+기타)
    final movableTotal = _sumFromAvgOrFallback(
      avgKey: 'averageMovableAssetsValuation',
      overviewFallbackKey: 'movableAssetsTotal',
    );
    final otherAssetsTotal = _sumFromAvgOrFallback(
      avgKey: 'averageOtherAssetsValuation',
      overviewFallbackKey: 'otherAssetsTotal',
    );
    final otherTotal = movableTotal + otherAssetsTotal;

    return OverviewMetricsModel(
      netWorthText: netWorthText,
      avgNetWorthText: avgNetWorthText,
      participantsText: participantsText,
      realEstateText: AmountFormatter.formatWonCompact(realEstateTotal.toDouble()),
      securitiesText: AmountFormatter.formatWonCompact(securitiesTotal.toDouble()),
      cryptoText: AmountFormatter.formatWonCompact(cryptoTotal.toDouble()),
      otherText: AmountFormatter.formatWonCompact(otherTotal.toDouble()),
    );
  }

  static num? _asNum(dynamic v) {
    if (v is num) return v;
    return num.tryParse(v?.toString() ?? '');
  }

  /// assetComposition 안에서 type 이름 후보들 중 하나와 맞는 totalValuation을 뽑아온다.
  static num _pickTotalFromComposition(
    List<Map<String, dynamic>> rows, {
    required List<String> candidates,
  }) {
    for (final row in rows) {
      final type = row['type']?.toString().toLowerCase() ?? '';
      for (final cand in candidates) {
        if (type.contains(cand.toLowerCase())) {
          final tv = row['totalValuation'];
          if (tv is num) return tv;
          final parsed = num.tryParse(tv?.toString() ?? '');
          if (parsed != null) return parsed;
        }
      }
    }
    return 0;
  }
}

/// 자산 구성 비율 섹션 한 줄 (ex. "부동산 / 61.2% / ₩1.2T")
class AssetCompositionRowModel {
  final String label;        // ex. "부동산"
  final String pctText;      // "61.2%" 처럼 표시용
  final String amountText;   // compact KRW

  AssetCompositionRowModel({
    required this.label,
    required this.pctText,
    required this.amountText,
  });

  /// vm.assetComposition:
  /// [
  ///   {
  ///     "type": "부동산",
  ///     "percentage": 65.1234,
  ///     "totalValuation": 1338394438741958,
  ///   },
  ///   ...
  /// ]
  static List<AssetCompositionRowModel> listFromSnapshot(
    DashboardSnapshotVM vm,
  ) {
    return vm.assetComposition.map<AssetCompositionRowModel>((row) {
      final type = row['type']?.toString() ?? '';
      final pctNum = row['percentage'];
      final totValNum = row['totalValuation'];

      final pctText = (pctNum is num) ? '${pctNum.toStringAsFixed(1)}%' : '-';

      final amountText = (totValNum is num)
          ? AmountFormatter.formatWonCompact(totValNum.toDouble())
          : '-';

      return AssetCompositionRowModel(
        label: type,
        pctText: pctText,
        amountText: amountText,
      );
    }).toList(growable: false);
  }
}

/// "자산별 최대 보유자" 리스트의 각 항목.
/// vm.topAssetRankings:
/// [
///   {
///     "assetType": "부동산",
///     "topHolderName": "홍길동",
///     "amount": 5081000000000,
///     "extra": "법원행정처 · 기획조정실장",
///     "personId": "kw_person_123",      // ← 있을 수도, 없을 수도
///     "holderId": "kw_person_123",      // ← 있을 수도, 없을 수도
///     "topHolderId": "kw_person_123",   // ← 이름만 다른 케이스
///     "person_id": "kw_person_123",     // ← snake
///     "holder_id": "kw_person_123",     // ← snake
///   },
///   ...
/// ]
class TopRankingRowModel {
  final String category;     // ex. "부동산"
  final String holder;       // ex. "홍길동"
  final String amountText;   // ex. "₩5.1T"
  final String extra;        // ex. "법원행정처 · 기획조정실장"
  final String? personId;    // 상세 화면에서 ref.watch(kwPersonSnapshotProvider(personId)) 하기 위함
  final String? holderId;    // 혹시 다른 id 스키마를 쓰는 곳을 위한 예비 필드

  TopRankingRowModel({
    required this.category,
    required this.holder,
    required this.amountText,
    required this.extra,
    this.personId,
    this.holderId,
  });

  static List<TopRankingRowModel> listFromSnapshot(
    DashboardSnapshotVM vm,
  ) {
    return vm.topAssetRankings.map<TopRankingRowModel>((r) {
      final assetType = r['assetType']?.toString() ?? '';
      final holderName = r['topHolderName']?.toString() ?? '';
      final amountNumDynamic = r['amount'] ?? r['totalValuation'];
      final extraText = r['extra']?.toString() ?? '';

      // ✅ 다양한 id 키를 흡수해서 overview_page.dart 에서
      //    row.personId / row.holderId 그대로 접근해도 안 터지게 한다.
      final extractedPersonId = (r['personId'] ??
              r['person_id'] ??
              r['topHolderId'] ??
              r['top_holder_id'])
          ?.toString();
      final extractedHolderId = (r['holderId'] ??
              r['holder_id'] ??
              r['topHolderId'] ??
              r['top_holder_id'])
          ?.toString();

      double? amountDouble;
      if (amountNumDynamic is num) {
        amountDouble = amountNumDynamic.toDouble();
      } else {
        final parsed = num.tryParse(amountNumDynamic?.toString() ?? '');
        amountDouble = parsed?.toDouble();
      }

      final amountText =
          (amountDouble == null) ? '-' : AmountFormatter.formatWonCompact(amountDouble);

      return TopRankingRowModel(
        category: assetType,
        holder: holderName,
        amountText: amountText,
        extra: extraText,
        personId: extractedPersonId,
        holderId: extractedHolderId,
      );
    }).toList(growable: false);
  }
}

/// 차량 보유 현황 섹션을 위한 Presenter.
/// VehicleStatsVM 안의 값을 전부 화면용 텍스트로 바꿔준다.
///
/// VehicleStatsVM 예상 필드:
///   - totalVehicles (int)
///   - totalOwners (int)
///   - avgVehiclesPerOwner (double)
///   - avgCarValue (int)
///   - maxHolderName (String)
///   - maxHolderCount (int)
///   - maxHolderOrgTitle (String)
///   - mostExpensiveCar (Map { ownerName, valueKRW, desc })
class VehicleStatsPresenter {
  final String totalVehiclesText;        // "32"
  final String totalOwnersText;          // "18"
  final String avgVehiclesPerOwnerText;  // "1.8"
  final String avgCarValueText;          // "₩3.2B"
  final String maxHolderName;            // "홍길동"
  final String maxHolderCountText;       // "5대"
  final String maxHolderOrgTitle;        // "법원행정처 · 국장"
  final String mostExpensiveOwnerName;   // "이몽룡"
  final String mostExpensiveCarValue;    // "₩1.2B"
  final String mostExpensiveCarDesc;     // "람보르기니 ~~"

  VehicleStatsPresenter({
    required this.totalVehiclesText,
    required this.totalOwnersText,
    required this.avgVehiclesPerOwnerText,
    required this.avgCarValueText,
    required this.maxHolderName,
    required this.maxHolderCountText,
    required this.maxHolderOrgTitle,
    required this.mostExpensiveOwnerName,
    required this.mostExpensiveCarValue,
    required this.mostExpensiveCarDesc,
  });

  factory VehicleStatsPresenter.fromVehicleStats(VehicleStatsVM stats) {
    // 숫자 → 텍스트
    final totalVehiclesText = stats.totalVehicles.toString();
    final totalOwnersText = stats.totalOwners.toString();

    // avgVehiclesPerOwner 한 자리 소수만 보여주고 (정수면 정수)
    final avgPerOwner = stats.avgVehiclesPerOwner;
    final avgVehiclesPerOwnerText = _fmtDoubleTidy(avgPerOwner);

    // 평균 차량 가치
    final avgCarValText = AmountFormatter.formatWonCompact(stats.avgCarValue.toDouble());

    // 최다 보유자
    final maxHolderName = stats.maxHolderName;
    final maxHolderCountText = '${stats.maxHolderCount}대';
    final maxHolderOrgTitle = stats.maxHolderOrgTitle;

    // 가장 비싼 차량
    final mostCarOwnerName = stats.mostExpensiveCar['ownerName']?.toString() ?? '-';

    final mostCarValueNumDyn = stats.mostExpensiveCar['valueKRW'];
    double mostCarValueDouble;
    if (mostCarValueNumDyn is num) {
      mostCarValueDouble = mostCarValueNumDyn.toDouble();
    } else {
      mostCarValueDouble =
          num.tryParse(mostCarValueNumDyn?.toString() ?? '0')?.toDouble() ?? 0;
    }

    final mostCarValueText = AmountFormatter.formatWonCompact(mostCarValueDouble);
    final mostCarDesc = stats.mostExpensiveCar['desc']?.toString() ?? '';

    return VehicleStatsPresenter(
      totalVehiclesText: totalVehiclesText,
      totalOwnersText: totalOwnersText,
      avgVehiclesPerOwnerText: avgVehiclesPerOwnerText,
      avgCarValueText: avgCarValText,
      maxHolderName: maxHolderName,
      maxHolderCountText: maxHolderCountText,
      maxHolderOrgTitle: maxHolderOrgTitle,
      mostExpensiveOwnerName: mostCarOwnerName,
      mostExpensiveCarValue: mostCarValueText,
      mostExpensiveCarDesc: mostCarDesc,
    );
  }

  /// 소수점 깔끔하게:
  ///  - 2.0  -> "2"
  ///  - 1.75 -> "1.8" (한 자리 반올림)
  static String _fmtDoubleTidy(double v) {
    final rounded1 = (v * 10).roundToDouble() / 10.0;
    final isInt = rounded1.truncateToDouble() == rounded1;
    return isInt ? rounded1.toInt().toString() : rounded1.toStringAsFixed(1);
  }
}

// ─────────────────────────────────────────────
// INSIGHTS PAGE용 모델들
// ─────────────────────────────────────────────

/// Insights 전체 화면에서 필요한 파생 데이터를 한 번에 묶은 모델.
/// 페이지에서 DashboardSnapshotVM 받아오면
///   final bundle = InsightsBundle.fromSnapshot(vm);
/// 로 만들고,
/// 헤더 / KPI / Distribution 위젯은 bundle 안의 서브모델들만 쓴다.
class InsightsBundle {
  final InsightsHeaderInfo header;
  final InsightsKpiModel kpi;
  final DistributionModel distribution;

  InsightsBundle({
    required this.header,
    required this.kpi,
    required this.distribution,
  });

  factory InsightsBundle.fromSnapshot(DashboardSnapshotVM vm) {
    return InsightsBundle(
      header: InsightsHeaderInfo(
        title: 'Insights',
        subtitle: '보유 현황 & 랭킹',
      ),
      kpi: InsightsKpiModel.fromSnapshot(vm),
      distribution: DistributionModel.fromSnapshot(vm),
    );
  }
}

/// Insights 헤더 전용
class InsightsHeaderInfo {
  final String title;     // "Insights"
  final String subtitle;  // "보유 현황 & 랭킹"

  InsightsHeaderInfo({
    required this.title,
    required this.subtitle,
  });
}

/// Insights KPI 전용
/// (숫자 가공/포맷은 전부 여기서 끝낸다)
class InsightsKpiModel {
  final String totalNetWorth;          // 순자산 총액
  final String avgNetWorthPerPerson;   // 1인 평균 순자산
  final String realEstateTotal;        // 부동산 총액
  final String cryptoTotal;            // 디지털자산 총액

  InsightsKpiModel({
    required this.totalNetWorth,
    required this.avgNetWorthPerPerson,
    required this.realEstateTotal,
    required this.cryptoTotal,
  });

  factory InsightsKpiModel.fromSnapshot(DashboardSnapshotVM vm) {
    final persons = vm.totalPersons;

    // 전체 순자산 총액 (우선순위: netWorthTotal -> netValuation -> totalNetWorth)
    num? netWorthTotalNum;
    final rawTotal =
        vm.overviewCards['netWorthTotal'] ??
            vm.overviewCards['netValuation'] ??
            vm.overviewCards['totalNetWorth'];

    if (rawTotal is num) {
      netWorthTotalNum = rawTotal;
    } else {
      netWorthTotalNum = num.tryParse(rawTotal?.toString() ?? '');
    }

    final totalNetWorthText = (netWorthTotalNum == null)
        ? '-'
        : AmountFormatter.formatWonCompact(netWorthTotalNum.toDouble());

    final avgNetWorthPerPersonText = (() {
      if (netWorthTotalNum == null || persons == 0) return '-';
      final perHead = netWorthTotalNum / persons;
      return AmountFormatter.formatWonCompact(perHead.toDouble());
    })();

    num sumFromAvg(String avgKey) {
      final avgVal = _asNum(vm.averagesCards[avgKey]);
      if (avgVal != null) return avgVal * persons;
      return 0;
    }

    // 부동산
    num realEstateTotalNum = sumFromAvg('averageRealEstateValuation');
    if (realEstateTotalNum == 0) {
      // overview fallback
      realEstateTotalNum = _asNum(vm.overviewCards['realEstateTotal']) ?? 0;
    }

    // 디지털자산
    num digitalTotalNum = sumFromAvg('averageDigitalAssetsValuation');
    if (digitalTotalNum == 0) {
      // overview fallback
      digitalTotalNum = _asNum(vm.overviewCards['digitalAssetsTotal']) ?? 0; // ✅ repo 키
    }
    if (digitalTotalNum == 0) {
      // 마지막으로 composition에서 주워온다.
      digitalTotalNum = OverviewMetricsModel._pickTotalFromComposition(
        vm.assetComposition,
        candidates: const [
          '디지털자산',
          '디지털',
          'crypto',
          'digital',
          'digitalassets', // ✅ lower
          'digitalAssets', // ✅ 카멜
        ],
      );
    }

    final realEstateTotalText =
        AmountFormatter.formatWonCompact(realEstateTotalNum.toDouble());
    final cryptoTotalText =
        AmountFormatter.formatWonCompact(digitalTotalNum.toDouble());

    return InsightsKpiModel(
      totalNetWorth: totalNetWorthText,
      avgNetWorthPerPerson: avgNetWorthPerPersonText,
      realEstateTotal: realEstateTotalText,
      cryptoTotal: cryptoTotalText,
    );
  }

  static num? _asNum(dynamic v) {
    if (v is num) return v;
    return num.tryParse(v?.toString() ?? '');
  }
}

/// 자산 비중 분포(Distribution) 시각화용 모델
/// DashboardSnapshotVM.assetComposition 의 percentage를 막대 높이 배열로 가공
class DistributionModel {
  final List<int> barHeights; // 막대 상대 높이값들
  final bool hasData;

  DistributionModel({
    required this.barHeights,
    required this.hasData,
  });

  /// vm.assetComposition:
  /// [
  ///   {
  ///     "type": "부동산",
  ///     "percentage": 35.2,
  ///     "totalValuation": ...,
  ///     "count": ...,
  ///   },
  ///   ...
  /// ]
  ///
  /// percentage들을 막대 그래프용 스케일(int)로 변환한다.
  factory DistributionModel.fromSnapshot(DashboardSnapshotVM vm) {
    final bars = <int>[];
    for (final row in vm.assetComposition) {
      final pct = row['percentage'];
      if (pct is num) {
        // 예: 35.2 -> *10 => 352 → round
        // 너무 작아 안 보일 수 있으니 *10 정도로 부풀림 유지
        bars.add((pct * 10).round());
      }
    }
    return DistributionModel(
      barHeights: bars,
      hasData: bars.isNotEmpty,
    );
  }
}

/// TopHoldingsSectionVM -> 화면용 presenter
/// provider에서 받아온 sectionVm을 TopHoldingsPresenter로 변환해주고,
/// UI는 이 presenter만 사용한다.
class TopHoldingsPresenter {
  final List<TopHoldingRowPresenter> rows;

  TopHoldingsPresenter({
    required this.rows,
  });

  factory TopHoldingsPresenter.fromVM(TopHoldingsSectionVM vm) {
    final items = vm.items;
    final rows = <TopHoldingRowPresenter>[];

    for (var i = 0; i < items.length; i++) {
      final raw = items[i];
      final rank = i + 1;

      final label = raw['label']?.toString() ?? '';
      final holdersNum = raw['holders'];
      final totalValNum = raw['totalValuation'];

      // totalValNum -> compact KRW
      double totalValDouble = 0;
      if (totalValNum is num) {
        totalValDouble = totalValNum.toDouble();
      } else {
        totalValDouble =
            num.tryParse(totalValNum?.toString() ?? '0')?.toDouble() ?? 0;
      }

      final totalValText = AmountFormatter.formatWonCompact(totalValDouble);

      final holdersInt = (holdersNum is num) ? holdersNum.toInt() : 0;
      final holdersText = '보유자 ${holdersInt}명';

      rows.add(
        TopHoldingRowPresenter(
          rank: rank,
          name: label,
          totalValText: totalValText,
          holdersText: holdersText,
          highlight: rank <= 3,
        ),
      );
    }

    return TopHoldingsPresenter(rows: rows);
  }

  /// 데이터가 아직 안 왔을 때(TopHoldings provider 비동기 로딩 중) 안전 fallback
  factory TopHoldingsPresenter.empty() {
    return TopHoldingsPresenter(rows: const []);
  }
}

/// TopHoldingsPresenter.rows가 그리는 각 줄
class TopHoldingRowPresenter {
  final int rank;
  final String name;
  final String totalValText;
  final String holdersText;
  final bool highlight;

  TopHoldingRowPresenter({
    required this.rank,
    required this.name,
    required this.totalValText,
    required this.holdersText,
    required this.highlight,
  });
}

// ─────────────────────────────────────────────
// Insights 최종 묶음 (Dashboard + TopHoldings)
// ─────────────────────────────────────────────

/// 페이지 빌더에서 이거 하나만 받으면 됨.
/// - kwDashboardProvider → DashboardSnapshotVM
/// - kwTopHoldingsSectionProvider → TopHoldingsSectionVM
/// 둘을 한 번에 프레젠터로 정리해둔 엔드포인트.
class InsightsPageBundle {
  final InsightsBundle insights;            // 헤더, KPI, distribution
  final TopHoldingsPresenter topHoldings;   // 하단 랭킹 리스트

  InsightsPageBundle({
    required this.insights,
    required this.topHoldings,
  });

  /// 대시보드도 있고 탑홀딩도 있을 때
  factory InsightsPageBundle.from(
    DashboardSnapshotVM snapshot,
    TopHoldingsSectionVM section,
  ) {
    return InsightsPageBundle(
      insights: InsightsBundle.fromSnapshot(snapshot),
      topHoldings: TopHoldingsPresenter.fromVM(section),
    );
  }

  /// 대시보드만 먼저 들어왔고, 탑홀딩은 나중에 들어올 때
  factory InsightsPageBundle.fromSnapshotOnly(DashboardSnapshotVM snapshot) {
    return InsightsPageBundle(
      insights: InsightsBundle.fromSnapshot(snapshot),
      topHoldings: TopHoldingsPresenter.empty(),
    );
  }
}
