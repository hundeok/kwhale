// lib/shared/codec/kw_json_codec.dart
//
// K-Whale JSON Codec (ULTIMATE, 2025-10)
// - 네가 방금 해부한 JSON 구조에 100% 맞춘 버전
// - 원본 라벨 절대 안 잃어버림 (rawAssetType / rawOwner / rawDetail 보존)
// - 채무(debt) 정식 지원 → 합계에서 뺄 수 있게 includeInTotal 내려줌
// - yearlyData까지 파싱해서 실제 신고서 단위도 ParsedRow로 만들 수 있게 함
// - 그래도 기존 ingest(KWIngestDS) 가 안 깨지도록 ParsedRow 시그니처는 유지
//
// JSON 전제:
// {
//   "metadata": {...},
//   "statistics": {...},
//   "allAssets": [ {...}, ... ],
//   "yearlyData": {
//      "2024": [ { filing-like + assets[] }, ... ],
//      "2025": [ ... ]
//   }
// }
//
// ※ NOTE
// - 기존 코드에서 iterateAllAssets(...) 만 쓰던 곳은 그대로 둬도 됨
// - 연도별 신고서도 ingest 하고 싶으면 iterateYearlyData(...) 를 추가로 돌리면 됨
// - 나중에 repo에서 "채무는 빼고" 쿼리하려면: if (row.asset.includeInTotal) ... 하면 끝

import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;

import '../utils/kw_normalizer.dart';

// 고정 에셋 경로
const kKWhaleJsonAssetPath = 'assets/kwhale_data.json';

// ─────────────────────────────────────────────────────────
// 1. 통계/대시보드 DTO
// ─────────────────────────────────────────────────────────

class KWStatsSnapshot {
  final DateTime? exportDate;
  final int totalPersons;
  final Map<String, num> overview;
  final Map<String, num> averages;
  final List<KWComposition> assetComposition;
  final KWHolders highestHolders;
  final List<KWGeoAgg> realEstateAgg;
  final Map<String, dynamic>? vehicleStats;
  final String? notes;

  KWStatsSnapshot({
    required this.exportDate,
    required this.totalPersons,
    required this.overview,
    required this.averages,
    required this.assetComposition,
    required this.highestHolders,
    required this.realEstateAgg,
    this.vehicleStats,
    this.notes,
  });

  factory KWStatsSnapshot.fromMap(Map<String, dynamic> map) {
    DateTime? parseDateSafe(Object? v) {
      if (v == null) return null;
      try {
        return DateTime.parse(v.toString()).toUtc();
      } catch (_) {
        return null;
      }
    }

    Map<String, num> numMapFrom(dynamic src) {
      if (src is Map) {
        final out = <String, num>{};
        src.forEach((key, value) {
          if (value is num) {
            out[key.toString()] = value;
          } else {
            final parsed =
                int.tryParse(value?.toString().replaceAll(',', '') ?? '');
            if (parsed != null) {
              out[key.toString()] = parsed;
            }
          }
        });
        return out;
      }
      return const <String, num>{};
    }

    // composition
    final compList = <KWComposition>[];
    final rawComp = map['assetComposition'];
    if (rawComp is List) {
      for (final item in rawComp) {
        if (item is Map) {
          compList.add(KWComposition.fromMap(
            Map<String, dynamic>.from(item),
          ));
        }
      }
    }

    // highestHolders
    KWHolders holders;
    final rawHh = map['highestHolders'];
    if (rawHh is Map) {
      holders = KWHolders.fromMap(Map<String, dynamic>.from(rawHh));
    } else {
      holders = KWHolders.empty();
    }

    // realEstateAgg
    final reaList = <KWGeoAgg>[];
    final rawRea = map['realEstateAgg'];
    if (rawRea is List) {
      for (final item in rawRea) {
        if (item is Map) {
          reaList.add(KWGeoAgg.fromMap(Map<String, dynamic>.from(item)));
        }
      }
    }

    return KWStatsSnapshot(
      exportDate: parseDateSafe(map['exportDate']),
      totalPersons: (() {
        final v = map['totalPersons'];
        if (v is num) return v.toInt();
        if (v is String) {
          final parsed = int.tryParse(v.replaceAll(',', ''));
          return parsed ?? 0;
        }
        return 0;
      })(),
      overview: numMapFrom(map['overview']),
      averages: numMapFrom(map['averages']),
      assetComposition: compList,
      highestHolders: holders,
      realEstateAgg: reaList,
      vehicleStats: map['vehicleStats'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(map['vehicleStats'])
          : null,
      notes: map['notes']?.toString(),
    );
  }
}

class KWComposition {
  final String type;
  final int totalValuation;
  final int count;
  final double percentage;

  KWComposition({
    required this.type,
    required this.totalValuation,
    required this.count,
    required this.percentage,
  });

  factory KWComposition.fromMap(Map<String, dynamic> map) {
    return KWComposition(
      type: (map['type'] ?? '').toString(),
      totalValuation: _parseKRW(map['totalValuation']),
      count: (map['count'] is num) ? (map['count'] as num).toInt() : 0,
      percentage: (map['percentage'] is num)
          ? (map['percentage'] as num).toDouble()
          : 0.0,
    );
  }
}

class KWHolders {
  final KWHoldItem netWorth;
  final KWHoldItem securities;
  final KWHoldItem digitalAssets;
  final KWHoldItem realEstate;
  final KWHoldItem movableAssets;
  final KWHoldItem otherAssets;

  KWHolders({
    required this.netWorth,
    required this.securities,
    required this.digitalAssets,
    required this.realEstate,
    required this.movableAssets,
    required this.otherAssets,
  });

  factory KWHolders.fromMap(Map<String, dynamic> map) {
    KWHoldItem item(dynamic src) {
      if (src is Map) {
        return KWHoldItem.fromMap(Map<String, dynamic>.from(src));
      }
      return KWHoldItem.empty();
    }

    return KWHolders(
      netWorth: item(map['netWorth']),
      securities: item(map['securities']),
      digitalAssets: item(map['digitalAssets']),
      realEstate: item(map['realEstate']),
      movableAssets: item(map['movableAssets']),
      otherAssets: item(map['otherAssets']),
    );
  }

  factory KWHolders.empty() => KWHolders(
        netWorth: KWHoldItem.empty(),
        securities: KWHoldItem.empty(),
        digitalAssets: KWHoldItem.empty(),
        realEstate: KWHoldItem.empty(),
        movableAssets: KWHoldItem.empty(),
        otherAssets: KWHoldItem.empty(),
      );
}

class KWHoldItem {
  final String name;
  final String org;
  final String title;
  final int amount;

  KWHoldItem({
    required this.name,
    required this.org,
    required this.title,
    required this.amount,
  });

  factory KWHoldItem.fromMap(Map<String, dynamic> map) {
    return KWHoldItem(
      name: (map['name'] ?? '').toString(),
      org: (map['org'] ?? '').toString(),
      title: (map['title'] ?? '').toString(),
      amount: _parseKRW(map['amount']),
    );
  }

  factory KWHoldItem.empty() =>
      KWHoldItem(name: '', org: '', title: '', amount: 0);
}

class KWGeoAgg {
  final String level;
  final String locationName;
  final int totalAssets;
  final int totalPersons;
  final int totalValuation;
  final String? parent;

  KWGeoAgg({
    required this.level,
    required this.locationName,
    required this.totalAssets,
    required this.totalPersons,
    required this.totalValuation,
    required this.parent,
  });

  factory KWGeoAgg.fromMap(Map<String, dynamic> map) {
    return KWGeoAgg(
      level: (map['level'] ?? '').toString(),
      locationName: (map['locationName'] ?? '').toString(),
      totalAssets: (map['totalAssets'] is num)
          ? (map['totalAssets'] as num).toInt()
          : 0,
      totalPersons: (map['totalPersons'] is num)
          ? (map['totalPersons'] as num).toInt()
          : 0,
      totalValuation: _parseKRW(map['totalValuation']),
      parent: map['parent']?.toString(),
    );
  }
}

// ─────────────────────────────────────────────────────────
// 2. ParsedRow & 구성요소
// ─────────────────────────────────────────────────────────

class ParsedRow {
  final KWPerson person;
  final FilingStub filing;
  final KWAsset asset;
  final List<KWHolding> holdings;
  final KWGeoProperty? geo;

  ParsedRow({
    required this.person,
    required this.filing,
    required this.asset,
    required this.holdings,
    required this.geo,
  });
}

class KWPerson {
  final String id;
  final String name;
  final String org;
  final String title;
  final List<String> aliases;
  final List<String> roles;

  KWPerson({
    required this.id,
    required this.name,
    required this.org,
    required this.title,
    this.aliases = const <String>[],
    this.roles = const <String>[],
  });

  factory KWPerson.fromMap(Map<String, dynamic> map) {
    return KWPerson(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      org: (map['org'] ?? '').toString(),
      title: (map['title'] ?? '').toString(),
      aliases: _asStringList(
        map['aliases'] ??
            map['personAliases'] ??
            map['altNames'] ??
            const <dynamic>[],
      ),
      roles: _asStringList(
        map['roles'] ??
            map['roleTags'] ??
            const <dynamic>[],
      ),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'org': org,
        'title': title,
        'aliases': aliases,
        'roles': roles,
      };
}

class FilingStub {
  final String id;
  final String personId;
  final DateTime registeredDate;
  FilingStub({
    required this.id,
    required this.personId,
    required this.registeredDate,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'personId': personId,
        'registeredDate': registeredDate.toUtc().toIso8601String(),
      };

  factory FilingStub.fromMap(Map<String, dynamic> map) {
    final dt = _parseDate(map['registeredDate']) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return FilingStub(
      id: (map['id'] ?? '').toString(),
      personId: (map['personId'] ?? '').toString(),
      registeredDate: dt,
    );
  }
}

// ─────────────────────────────────────────────────────────
// 3. 자산/소유자 ENUM (확장)
// ─────────────────────────────────────────────────────────

enum KWAssetType {
  building,
  land,
  stock,
  bond,
  digitalAsset,
  deposit,
  movable,
  membership,
  cash,
  equityShare,
  politicalDeposit,
  antiqueArt,
  goldPlatinum,
  jewelry,
  refusal,
  intellectualProperty,
  nonprofitDonation,
  debt, // ✅ 새로 추가: "채무" 용
  other,
}

enum KWOwnerType {
  self,
  spouse,
  eldestSon,
  secondSon,
  eldestDaughter,
  secondDaughter,
  mother,
  father,
  child,
  grandchild,
  other,
}

class KWAsset {
  final String id;
  final String filingId;
  final KWAssetType type;
  final String? subType;
  final String? detail;
  final int valuation;
  final KWOwnerType owner;
  final int difference;
  final String? address;
  final double? latitude;
  final double? longitude;

  // 추가 필드
  final String personId;
  final String declaredPeriod;
  final String? locationId;
  final String category;

  // 새로 담는 "원본 보존" 필드
  final String rawAssetType;
  final String rawOwner;
  final String rawDetail;

  // 우리 쪽에서 파생한 상위축 (예: realEstate / security / crypto / deposit / debt / other)
  final String assetKind;

  // "채무는 합계에서 뺀다" 같은 걸 위해 지정
  final bool includeInTotal;

  KWAsset({
    required this.id,
    required this.filingId,
    required this.type,
    required this.subType,
    required this.detail,
    required this.valuation,
    required this.owner,
    required this.difference,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.personId,
    required this.declaredPeriod,
    required this.locationId,
    required this.category,
    required this.rawAssetType,
    required this.rawOwner,
    required this.rawDetail,
    required this.assetKind,
    required this.includeInTotal,
  });
}

class KWHolding {
  final String id;
  final String assetId;
  final String name;
  final int shares;

  KWHolding({
    required this.id,
    required this.assetId,
    required this.name,
    required this.shares,
  });
}

class KWGeoProperty {
  final String id;
  final String assetId;
  final String? sido;
  final String? gu;
  final String? dong;
  final String? address;
  final double? lat;
  final double? lng;
  KWGeoProperty({
    required this.id,
    required this.assetId,
    required this.sido,
    required this.gu,
    required this.dong,
    required this.address,
    required this.lat,
    required this.lng,
  });
}

// ─────────────────────────────────────────────────────────
// 4. 로더
// ─────────────────────────────────────────────────────────

Future<Map<String, dynamic>> loadKWhaleRootFromAssets({
  String path = kKWhaleJsonAssetPath,
}) async {
  final raw = await rootBundle.loadString(path);
  final map = jsonDecode(raw) as Map<String, dynamic>;
  return map;
}

// ─────────────────────────────────────────────────────────
// 5. 유틸
// ─────────────────────────────────────────────────────────

int _parseKRW(Object? v) {
  if (v == null) return 0;
  final s = v.toString().replaceAll(',', '').trim();
  if (s.isEmpty) return 0;
  return int.tryParse(s) ?? 0;
}

DateTime? _parseDate(Object? v) {
  if (v == null) return null;
  try {
    return DateTime.parse(v.toString()).toUtc();
  } catch (_) {
    return null;
  }
}

String _norm(String? s) => (s ?? '').trim();

String _compactKey(String raw) =>
    raw.replaceAll(RegExp(r'\s+'), '').replaceAll(',', '').trim();

String _hash64(String input) {
  const fnvPrime = 1099511628211;
  const offsetBasis = 1469598103934665603;
  var hash = offsetBasis;
  for (final codeUnit in input.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * fnvPrime) & 0xFFFFFFFFFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

String _toDeclaredPeriod(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month;
  if (m <= 0) return '$y-00';
  return '$y-${m.toString().padLeft(2, '0')}';
}

String? _buildLocationId({Object? sido, Object? gu, Object? dong}) {
  final s = _norm(sido?.toString());
  final g = _norm(gu?.toString());
  final d = _norm(dong?.toString());
  if (s.isEmpty && g.isEmpty && d.isEmpty) return null;
  return _hash64('$s|$g|$d');
}

List<String> _asStringList(dynamic v) {
  if (v == null) return const <String>[];
  if (v is List) {
    return v
        .map((e) => e?.toString() ?? '')
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }
  final s = v.toString().trim();
  if (s.isEmpty) return const <String>[];
  if (s.contains(',')) {
    return s
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
  }
  return <String>[s];
}

// ─────────────────────────────────────────────────────────
// 6. 원본 라벨 → enum 매핑 테이블
// ─────────────────────────────────────────────────────────

final Map<String, KWAssetType> _assetTypeMap = {
  _compactKey('건물'): KWAssetType.building,
  _compactKey('토지'): KWAssetType.land,
  _compactKey('증권'): KWAssetType.stock,
  _compactKey('채권'): KWAssetType.bond,
  _compactKey('가상자산'): KWAssetType.digitalAsset,
  _compactKey('디지털자산'): KWAssetType.digitalAsset,
  _compactKey('crypto'): KWAssetType.digitalAsset,
  _compactKey('virtualasset'): KWAssetType.digitalAsset,
  _compactKey('예금'): KWAssetType.deposit,
  _compactKey('동산'): KWAssetType.movable,
  _compactKey('회원권'): KWAssetType.membership,
  _compactKey('현금'): KWAssetType.cash,
  _compactKey('합명·합자·유한회사출자지분'): KWAssetType.equityShare,
  _compactKey('정치자금법에따른정치자금의수입및지출을위한예금계좌의예금'):
      KWAssetType.politicalDeposit,
  _compactKey('골동품및예술품'): KWAssetType.antiqueArt,
  _compactKey('금및백금'): KWAssetType.goldPlatinum,
  _compactKey('보석류'): KWAssetType.jewelry,
  _compactKey('고지거부'): KWAssetType.refusal,
  _compactKey('지식재산권'): KWAssetType.intellectualProperty,
  _compactKey('비영리법인에출연한재산'): KWAssetType.nonprofitDonation,
  // ✅ 채무 추가
  _compactKey('채무'): KWAssetType.debt,
  _compactKey('부채'): KWAssetType.debt,
};

final Map<String, KWOwnerType> _ownerMap = {
  _compactKey('본인'): KWOwnerType.self,
  _compactKey('배우자'): KWOwnerType.spouse,
  _compactKey('장남'): KWOwnerType.eldestSon,
  _compactKey('차남'): KWOwnerType.secondSon,
  _compactKey('장녀'): KWOwnerType.eldestDaughter,
  _compactKey('차녀'): KWOwnerType.secondDaughter,
  _compactKey('모'): KWOwnerType.mother,
  _compactKey('부'): KWOwnerType.father,
  _compactKey('자녀'): KWOwnerType.child,
  _compactKey('손자녀'): KWOwnerType.grandchild,
};

KWAssetType _mapAssetType(String? raw) {
  final key = _compactKey(raw ?? '');
  return _assetTypeMap[key] ?? KWAssetType.other;
}

KWOwnerType _mapOwner(String? raw) {
  final key = _compactKey(raw ?? '');
  return _ownerMap[key] ?? KWOwnerType.other;
}

// 카테고리(=DB에 저장할 짧은 축) + 상위축(assetKind) 동시 리턴용 헬퍼
class _CategoryPair {
  final String category;
  final String assetKind;
  final bool includeInTotal;
  const _CategoryPair(
    this.category,
    this.assetKind, {
    this.includeInTotal = true,
  });
}

_CategoryPair _mapAssetTypeToCategory(KWAssetType t) {
  switch (t) {
    case KWAssetType.deposit:
      return const _CategoryPair('deposit', 'deposit');
    case KWAssetType.stock:
    case KWAssetType.bond:
    case KWAssetType.equityShare:
      return const _CategoryPair('security', 'security');
    case KWAssetType.digitalAsset:
      return const _CategoryPair('digitalAsset', 'crypto');
    case KWAssetType.building:
    case KWAssetType.land:
      return const _CategoryPair('realEstate', 'realEstate');
    case KWAssetType.movable:
      return const _CategoryPair('movable', 'movable');
    case KWAssetType.politicalDeposit:
      return const _CategoryPair('deposit', 'deposit');
    case KWAssetType.debt:
      // ✅ 여기서부터는 합계 제외
      return const _CategoryPair('debt', 'debt', includeInTotal: false);
    default:
      return const _CategoryPair('other', 'other');
  }
}

// 노멀라이저 결과 → enum
KWAssetType _mapNormalizedAssetToEnum(
  KWNormalizedAsset norm,
  String? rawType,
) {
  switch (norm.category) {
    case 'security':
      if (norm.type == 'bond') return KWAssetType.bond;
      return KWAssetType.stock;
    case 'crypto':
      return KWAssetType.digitalAsset;
    case 'realEstate':
      if (norm.type == 'land') return KWAssetType.land;
      return KWAssetType.building;
    case 'deposit':
      return KWAssetType.deposit;
    case 'movable':
      return KWAssetType.movable;
    case 'debt':
      return KWAssetType.debt;
    default:
      return _mapAssetType(rawType);
  }
}

KWOwnerType _mapOwnerNorm(KWOwnerNorm norm, String? rawOwner) {
  switch (norm.owner) {
    case 'self':
      return KWOwnerType.self;
    case 'spouse':
      return KWOwnerType.spouse;
    case 'child':
      return KWOwnerType.child;
    case 'father':
      return KWOwnerType.father;
    case 'mother':
      return KWOwnerType.mother;
    case 'eldestSon':
      return KWOwnerType.eldestSon;
    case 'secondSon':
      return KWOwnerType.secondSon;
    case 'eldestDaughter':
      return KWOwnerType.eldestDaughter;
    case 'secondDaughter':
      return KWOwnerType.secondDaughter;
    case 'grandchild':
      return KWOwnerType.grandchild;
    default:
      return _mapOwner(rawOwner);
  }
}

// ─────────────────────────────────────────────────────────
// 7. statistics root → KWStatsSnapshot
// ─────────────────────────────────────────────────────────

KWStatsSnapshot parseStatsSnapshot(
  Map<String, dynamic>? statsRoot, {
  Map<String, dynamic>? metadata,
}) {
  final exportDate = _parseDate(metadata?['exportDate']);

  final overview = <String, num>{};
  final averages = <String, num>{};
  final composition = <KWComposition>[];
  var holders = KWHolders.empty();
  final geoAgg = <KWGeoAgg>[];

  if (statsRoot != null) {
    // overview
    final ov = statsRoot['overview'] as Map? ?? {};
    for (final e in ov.entries) {
      final k = e.key.toString();
      final v = e.value;
      overview[k] = (v is num) ? v : _parseKRW(v);
    }

    // averages
    final avg = statsRoot['averages'] as Map? ?? {};
    for (final e in avg.entries) {
      final k = e.key.toString();
      final v = e.value;
      averages[k] = (v is num) ? v : _parseKRW(v);
    }

    // 구버전 호환
    void ensureAvg(String wantKey, List<String> candidates) {
      if (averages.containsKey(wantKey)) return;
      for (final c in candidates) {
        final raw = avg[c];
        if (raw != null) {
          averages[wantKey] = (raw is num) ? raw : _parseKRW(raw);
          return;
        }
      }
    }

    ensureAvg('averageDigitalAssetsValuation', [
      'digitalAssetsAvg',
      'digitalAssetsAverage',
      'avgDigitalAsset',
      'avgDigitalAssets',
      'avgCrypto',
    ]);

    // composition
    final compList = statsRoot['assetComposition'] as List? ?? const [];
    for (final item in compList) {
      if (item is! Map) continue;
      composition.add(
        KWComposition(
          type: (item['type'] ?? '').toString(),
          totalValuation: _parseKRW(item['totalValuation']),
          count: (item['count'] is num) ? (item['count'] as num).toInt() : 0,
          percentage: (item['percentage'] is num)
              ? (item['percentage'] as num).toDouble()
              : 0.0,
        ),
      );
    }

    // highest holders
    final hh = statsRoot['highestHolders'] as Map? ?? {};
    holders = KWHolders.fromMap(Map<String, dynamic>.from(hh));

    // realEstateAgg
    final reAgg = statsRoot['realEstateAgg'] as List? ?? const [];
    for (final item in reAgg) {
      if (item is! Map) continue;
      geoAgg.add(KWGeoAgg.fromMap(Map<String, dynamic>.from(item)));
    }
  }

  final totalPersonsVal = (() {
    final mp = metadata?['totalPersons'];
    if (mp is num) return mp.toInt();
    if (mp is String) {
      final parsed = int.tryParse(mp.replaceAll(',', ''));
      if (parsed != null) return parsed;
    }
    final guess = overview['totalPersons'];
    if (guess is num) return guess.toInt();
    return 0;
  })();

  return KWStatsSnapshot(
    exportDate: exportDate,
    totalPersons: totalPersonsVal,
    overview: overview,
    averages: averages,
    assetComposition: composition,
    highestHolders: holders,
    realEstateAgg: geoAgg,
    vehicleStats:
        statsRoot?['vehicleStats'] as Map<String, dynamic>?, // 없으면 null
    notes: statsRoot?['notes']?.toString(),
  );
}

// ─────────────────────────────────────────────────────────
// 8. holdings 파싱
// ─────────────────────────────────────────────────────────

List<KWHolding> _parseHoldings(
  List<dynamic>? rawList, {
  required String assetId,
}) {
  if (rawList == null) return const [];
  final out = <KWHolding>[];

  for (final h in rawList) {
    if (h is! Map) continue;
    final mm = Map<String, dynamic>.from(h);

    final name = _norm(mm['name']?.toString());
    if (name.isEmpty) continue;

    final sharesVal = _parseKRW(mm['shares']);
    final hid = _hash64('$assetId|$name|$sharesVal');

    out.add(
      KWHolding(
        id: hid,
        assetId: assetId,
        name: name,
        shares: sharesVal,
      ),
    );
  }
  return out;
}

// ─────────────────────────────────────────────────────────
// 9. allAssets[] row → ParsedRow
// ─────────────────────────────────────────────────────────

ParsedRow parseAssetRow(
  Map<String, dynamic> row, {
  int? indexHint,
}) {
  final personName = _norm(row['personName']?.toString());
  final personOrg = _norm(row['personOrg']?.toString());
  final personTitle = _norm(row['personTitle']?.toString());

  final personAliases = _asStringList(
    row['personAliases'] ??
        row['aliases'] ??
        row['altNames'] ??
        const <dynamic>[],
  );
  final personRoles = _asStringList(
    row['personRoles'] ??
        row['roles'] ??
        row['roleTags'] ??
        const <dynamic>[],
  );

  final registeredDate = _parseDate(row['registeredDate']) ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  final personId = _hash64('$personName|$personOrg|$personTitle');
  final filingId = _hash64('$personId|${registeredDate.toIso8601String()}');
  final declaredPeriod = _toDeclaredPeriod(registeredDate);

  final rawType = _norm(row['assetType']?.toString());
  final rawSubType = _norm(row['assetSubType']?.toString());
  final rawDetail = _norm(row['assetDetail']?.toString());
  final rawOwner = _norm(row['owner']?.toString());

  final valuation = _parseKRW(row['valuation']);
  final difference = _parseKRW(row['difference']);

  final latVal = row['lat'];
  final lngVal = row['lng'];

  final double? lat = (latVal is num) ? latVal.toDouble() : null;
  final double? lng = (lngVal is num) ? lngVal.toDouble() : null;
  final address = _norm(row['address']?.toString());

  // 1차 노멀라이즈
  final normalized = KWNormalizer.normalizeAsset(
    rawAssetType: rawType,
    name: rawDetail.isNotEmpty ? rawDetail : null,
    detail: rawDetail.isNotEmpty ? rawDetail : null,
    sido: row['sido']?.toString(),
    gu: row['gu']?.toString(),
    dong: row['dong']?.toString(),
    address: address.isNotEmpty ? address : null,
  );

  final normalizedOwner = KWNormalizer.normalizeOwner(rawOwner);

  final locationId = _buildLocationId(
    sido: row['sido'],
    gu: row['gu'],
    dong: row['dong'],
  );

  // enum 매핑
  final assetTypeEnum = _mapNormalizedAssetToEnum(normalized, rawType);
  final ownerType = _mapOwnerNorm(normalizedOwner, rawOwner);
  final catPair = _mapAssetTypeToCategory(assetTypeEnum);

  // assetId
  final idxSuffix = (indexHint == null) ? '' : '#$indexHint';
  final assetId = _hash64(
    '$filingId|$rawType|$rawDetail|${ownerType.name}$idxSuffix',
  );

  final asset = KWAsset(
    id: assetId,
    filingId: filingId,
    type: assetTypeEnum,
    subType: rawSubType.isEmpty ? null : rawSubType,
    detail: rawDetail.isEmpty
        ? (normalized.label ?? null)
        : rawDetail,
    valuation: valuation < 0 ? 0 : valuation,
    owner: ownerType,
    difference: difference,
    address: address.isEmpty ? null : address,
    latitude: lat,
    longitude: lng,
    personId: personId,
    declaredPeriod: declaredPeriod,
    locationId: locationId,
    category: catPair.category,
    rawAssetType: rawType,
    rawOwner: rawOwner,
    rawDetail: rawDetail,
    assetKind: catPair.assetKind,
    includeInTotal: catPair.includeInTotal,
  );

  final holdingsList = _parseHoldings(
    row['holdings'] is List ? row['holdings'] as List : null,
    assetId: assetId,
  );

  KWGeoProperty? geo;
  if (lat != null && lng != null) {
    geo = KWGeoProperty(
      id: assetId,
      assetId: assetId,
      sido: _norm(row['sido']?.toString()),
      gu: _norm(row['gu']?.toString()),
      dong: _norm(row['dong']?.toString()),
      address: address.isEmpty ? null : address,
      lat: lat,
      lng: lng,
    );
  }

  return ParsedRow(
    person: KWPerson(
      id: personId,
      name: personName,
      org: personOrg,
      title: personTitle,
      aliases: personAliases,
      roles: personRoles,
    ),
    filing: FilingStub(
      id: filingId,
      personId: personId,
      registeredDate: registeredDate,
    ),
    asset: asset,
    holdings: holdingsList,
    geo: geo,
  );
}

// ─────────────────────────────────────────────────────────
// 10. yearlyData → ParsedRow (신고서 단위)
// ─────────────────────────────────────────────────────────

// yearlyData 는 이렇게 생겼다고 가정:
// "yearlyData": {
//   "2024": [
//     {
//       "personName": "...",
//       "personOrg": "...",
//       "personTitle": "...",
//       "disclosureDate": "...",
//       "assets": [ { ... allAssets 구조 ... }, ... ]
//     },
//     ...
//   ],
//   "2025": [ ... ]
// }
Iterable<ParsedRow> iterateYearlyData(Map<String, dynamic> root) sync* {
  final yd = root['yearlyData'];
  if (yd is! Map) return;

  for (final entry in yd.entries) {
    final year = entry.key.toString();
    final filings = entry.value;
    if (filings is! List) continue;

    for (final f in filings) {
      if (f is! Map) continue;
      final personName = _norm(f['personName']?.toString());
      final personOrg = _norm(f['personOrg']?.toString());
      final personTitle = _norm(f['personTitle']?.toString());
      final disclosureDate = _parseDate(f['disclosureDate']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

      // 여기서는 "연도+사람" 으로 filingId를 고정적으로 만든다.
      final personId = _hash64('$personName|$personOrg|$personTitle');
      final filingId =
          _hash64('$personId|${disclosureDate.toIso8601String()}|$year');

      final assets = f['assets'];
      if (assets is! List) continue;

      for (var i = 0; i < assets.length; i++) {
        final raw = assets[i];
        if (raw is! Map) continue;

        // yearlyData 쪽 자산도 allAssets와 구조 거의 같으니까 같은 파서로 돌리되
        // filingId는 위에서 만든 걸로 덮어쓴다.
        final base = parseAssetRow(
          raw.cast<String, dynamic>(),
          indexHint: i,
        );

        // filingId 차이만 교체
        final patchedFiling = FilingStub(
          id: filingId,
          personId: personId,
          registeredDate: disclosureDate,
        );

        final patchedAsset = KWAsset(
          id: base.asset.id,
          filingId: filingId,
          type: base.asset.type,
          subType: base.asset.subType,
          detail: base.asset.detail,
          valuation: base.asset.valuation,
          owner: base.asset.owner,
          difference: base.asset.difference,
          address: base.asset.address,
          latitude: base.asset.latitude,
          longitude: base.asset.longitude,
          personId: personId,
          declaredPeriod: _toDeclaredPeriod(disclosureDate),
          locationId: base.asset.locationId,
          category: base.asset.category,
          rawAssetType: base.asset.rawAssetType,
          rawOwner: base.asset.rawOwner,
          rawDetail: base.asset.rawDetail,
          assetKind: base.asset.assetKind,
          includeInTotal: base.asset.includeInTotal,
        );

        yield ParsedRow(
          person: base.person,
          filing: patchedFiling,
          asset: patchedAsset,
          holdings: base.holdings,
          geo: base.geo == null
              ? null
              : KWGeoProperty(
                  id: base.geo!.id,
                  assetId: base.geo!.assetId,
                  sido: base.geo!.sido,
                  gu: base.geo!.gu,
                  dong: base.geo!.dong,
                  address: base.geo!.address,
                  lat: base.geo!.lat,
                  lng: base.geo!.lng,
                ),
        );
      }
    }
  }
}

// ─────────────────────────────────────────────────────────
// 11. allAssets → ParsedRow
// ─────────────────────────────────────────────────────────

Iterable<ParsedRow> iterateAllAssets(Map<String, dynamic> root) sync* {
  final list = (root['allAssets'] as List?) ?? const <dynamic>[];
  for (var i = 0; i < list.length; i++) {
    final raw = list[i];
    if (raw is! Map) continue;
    final row = parseAssetRow(
      raw.cast<String, dynamic>(),
      indexHint: i,
    );
    yield row;
  }
}
