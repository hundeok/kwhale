// lib/shared/utils/kw_normalizer.dart
//
// K-Whale Normalizer (ULTIMATE / schema + legacy + UI unification)
//
// 역할
// - ingest 스키마(assetKind) 우선 분류
// - 구 덤프/옛날 문자열 폴백
// - UI에서 바로 쓰는 8축(enum)으로 고정
// - 증권/코인/부동산은 세부 정보 추가
// - 오너 정규화 + 가벼운 similarity
//
// 순수함수 모음. DI 없음.

import 'dart:math' as math;

// ─────────────────────────────────────────────
// UI에서 쓰는 최종 축
// ─────────────────────────────────────────────
enum KWUiAssetKind {
  all,                // 전체
  deposit,            // 예금
  securities,         // 증권/주식/펀드
  crypto,             // 코인/디지털자산
  liability,          // 채무/부채
  realEstateLand,     // 토지
  realEstateBuilding, // 건물/아파트
  other,              // 나머지
}

// ─────────────────────────────────────────────
// 정규화 결과 모델들
// ─────────────────────────────────────────────
class KWNormalizedAsset {
  /// 최상위 카테고리 (구축용): security | crypto | realEstate | deposit | liability | other
  final String category;
  /// 세부타입: stock | etf | bond | building | land | digitalAsset | deposit | liability ...
  final String type;
  /// 화면 표시용 라벨
  final String? label;
  /// UI 필터용 8축
  final KWUiAssetKind uiKind;

  final KWNormalizedSecurity? security;
  final KWNormalizedCrypto? crypto;
  final KWNormalizedRealEstate? realEstate;

  const KWNormalizedAsset({
    required this.category,
    required this.type,
    required this.uiKind,
    this.label,
    this.security,
    this.crypto,
    this.realEstate,
  });

  bool get isSecurity => category == 'security';
  bool get isCrypto => category == 'crypto';
  bool get isRealEstate => category == 'realEstate';
}

class KWNormalizedSecurity {
  final String market; // krx | us | hk | etf | etc
  final String? ticker;
  final List<String> tags;
  const KWNormalizedSecurity({
    required this.market,
    this.ticker,
    this.tags = const <String>[],
  });
}

class KWNormalizedCrypto {
  final String symbol;
  final String? network;
  final bool isJunkLike;
  const KWNormalizedCrypto({
    required this.symbol,
    this.network,
    this.isJunkLike = false,
  });
}

class KWNormalizedRealEstate {
  final String? sido;
  final String? gu;
  final String? dong;
  final String? address;
  const KWNormalizedRealEstate({
    this.sido,
    this.gu,
    this.dong,
    this.address,
  });
}

class KWOwnerNorm {
  final String owner; // self | spouse | child | ...
  final String raw;
  const KWOwnerNorm(this.owner, this.raw);
}

// ─────────────────────────────────────────────
// 노멀라이저 본체
// ─────────────────────────────────────────────
class KWNormalizer {
  KWNormalizer._();

  // ───────────── 공통 util ─────────────
  static String compactKey(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    return raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\s\.,\-\(\)\[\]·/\\]+'), '')
        .replaceAll(' ', '');
  }

  static String norm(String? s) => s?.trim() ?? '';

  static int parseKRW(Object? v) {
    if (v == null) return 0;
    final s = v.toString().replaceAll(',', '').trim();
    if (s.isEmpty) return 0;
    return int.tryParse(s) ?? 0;
  }

  // ───────────── 1. UI 8축 매퍼 (스키마 → UI) ─────────────
  ///
  /// 1순위: ingest 에서 준 schemaKind
  /// 2순위: typeName / category 에서 유추
  ///
  static KWUiAssetKind mapToUiKind({
    String? schemaKind,
    String? fallbackRaw,
    String? fallbackCat,
  }) {
    final s = (schemaKind ?? '').toLowerCase();
    switch (s) {
      case 'deposit':
        return KWUiAssetKind.deposit;
      case 'security':
        return KWUiAssetKind.securities;
      case 'digital_asset':
      case 'crypto':
      case 'virtual_asset':
        return KWUiAssetKind.crypto;
      case 'liability':
        return KWUiAssetKind.liability;
      case 'real_estate_land':
        return KWUiAssetKind.realEstateLand;
      case 'real_estate_building':
        return KWUiAssetKind.realEstateBuilding;
      case 'other':
        return KWUiAssetKind.other;
    }

    // 구 덤프 / 옛날 문자열 폴백
    final raw = (fallbackRaw?.isNotEmpty == true ? fallbackRaw! : (fallbackCat ?? ''))
        .toLowerCase();

    // 토지
    if (raw.contains('토지') ||
        raw.contains('land') ||
        raw.contains('대지') ||
        raw.contains('임야')) {
      return KWUiAssetKind.realEstateLand;
    }

    // 건물
    if (raw.contains('건물') ||
        raw.contains('building') ||
        raw.contains('아파트') ||
        raw.contains('부동산')) {
      return KWUiAssetKind.realEstateBuilding;
    }

    // 예금/현금성
    if (raw.contains('예금') ||
        raw.contains('deposit') ||
        raw.contains('현금') ||
        raw.contains('적금')) {
      return KWUiAssetKind.deposit;
    }

    // 채무/부채
    if (raw.contains('채무') ||
        raw.contains('부채') ||
        raw.contains('loan') ||
        raw.contains('liab')) {
      return KWUiAssetKind.liability;
    }

    // 증권
    if (raw.contains('stock') ||
        raw.contains('sec') ||
        raw.contains('equity') ||
        raw.contains('share') ||
        raw.contains('shares') ||
        raw.contains('증권') ||
        raw.contains('주식') ||
        raw.contains('펀드') ||
        raw.contains('신탁')) {
      return KWUiAssetKind.securities;
    }

    // 코인/디지털자산
    if (raw.contains('crypto') ||
        raw.contains('coin') ||
        raw.contains('bitcoin') ||
        raw.contains('token') ||
        raw.contains('가상') ||
        raw.contains('디지털자산') ||
        raw.contains('digital')) {
      return KWUiAssetKind.crypto;
    }

    return KWUiAssetKind.other;
  }

  // ───────────── 2. 한글 타입 → 내부 타입 ─────────────
  static const Map<String, String> _assetTypeMap = {
    // 부동산
    '건물': 'building',
    '건물및부속건물': 'building',
    '아파트': 'building',
    '다세대주택': 'building',
    '연립주택': 'building',
    '근린생활시설': 'building',
    '주택': 'building',
    '상가': 'building',
    '토지': 'land',
    '대지': 'land',
    '임야': 'land',
    '전': 'land',
    '답': 'land',
    // 증권
    '증권': 'stock',
    '주식': 'stock',
    '국내주식': 'stock',
    '해외주식': 'stock',
    '채권': 'bond',
    '국채': 'bond',
    '회사채': 'bond',
    '펀드': 'fund',
    '신탁': 'fund',
    // 가상자산
    '가상자산': 'digitalAsset',
    '코인': 'digitalAsset',
    '암호화폐': 'digitalAsset',
    // 예금/현금
    '예금': 'deposit',
    '현금': 'cash',
    '적금': 'deposit',
    '정기예금': 'deposit',
    // 기타
    '동산': 'movable',
    '회원권': 'membership',
    '지식재산권': 'intellectualProperty',
    '비영리법인에출연한재산': 'nonprofitDonation',
    '고지거부': 'refusal',
  };

  static (String type, String category) normalizeAssetType(String? rawType) {
    final key = compactKey(rawType);
    if (key.isEmpty) {
      return ('other', 'other');
    }

    // 1) 직접 매핑
    for (final e in _assetTypeMap.entries) {
      if (key == compactKey(e.key)) {
        final type = e.value;
        return (type, _mapTypeToCategory(type));
      }
    }

    // 2) 부분 키
    if (key.contains('가상자산') || key.contains('코인') || key.contains('암호화폐')) {
      return ('digitalAsset', 'crypto');
    }
    if (key.contains('주식') || key.contains('증권') || key.contains('지분')) {
      return ('stock', 'security');
    }
    if (key.contains('건물') || key.contains('부동산') || key.contains('아파트')) {
      return ('building', 'realEstate');
    }
    if (key.contains('토지') || key.contains('대지')) {
      return ('land', 'realEstate');
    }
    if (key.contains('예금') || key.contains('적금')) {
      return ('deposit', 'deposit');
    }

    return ('other', 'other');
  }

  static String _mapTypeToCategory(String type) {
    switch (type) {
      case 'stock':
      case 'bond':
      case 'fund':
        return 'security';
      case 'digitalAsset':
        return 'crypto';
      case 'building':
      case 'land':
        return 'realEstate';
      case 'deposit':
      case 'cash':
        return 'deposit';
      default:
        return 'other';
    }
  }

  // ───────────── 3. 소유자 정규화 ─────────────
  static const Map<String, String> _ownerMap = {
    '본인': 'self',
    '배우자': 'spouse',
    '처': 'spouse',
    '부': 'father',
    '모': 'mother',
    '부모': 'parent',
    '장남': 'eldestSon',
    '차남': 'secondSon',
    '장녀': 'eldestDaughter',
    '차녀': 'secondDaughter',
    '자녀': 'child',
    '손자녀': 'grandchild',
  };

  static KWOwnerNorm normalizeOwner(String? rawOwner) {
    final key = compactKey(rawOwner);
    if (key.isEmpty) return const KWOwnerNorm('self', '');
    for (final e in _ownerMap.entries) {
      if (key == compactKey(e.key)) {
        return KWOwnerNorm(e.value, rawOwner ?? '');
      }
    }
    if (key.contains('배우자')) return KWOwnerNorm('spouse', rawOwner ?? '');
    if (key.contains('자녀')) return KWOwnerNorm('child', rawOwner ?? '');
    return KWOwnerNorm('other', rawOwner ?? '');
  }

  // ───────────── 4. 증권 정규화 ─────────────
  static KWNormalizedSecurity normalizeSecurity(String? raw) {
    final src = norm(raw);
    final ck = compactKey(src);

    // 미국식 티커
    final usTicker = _tryUSLikeTicker(src);
    if (usTicker != null) {
      return KWNormalizedSecurity(market: 'us', ticker: usTicker);
    }

    // KRX 대표
    if (ck == '삼성전자' || ck == '삼성전자보통주') {
      return const KWNormalizedSecurity(market: 'krx', ticker: '005930');
    }
    if (ck == 'sk하이닉스' || ck == 'sk하이닉스주') {
      return const KWNormalizedSecurity(market: 'krx', ticker: '000660');
    }
    if (ck == '현대차' || ck == '현대자동차') {
      return const KWNormalizedSecurity(market: 'krx', ticker: '005380');
    }

    // ETF 감지
    final etf = _detectETF(src);
    if (etf != null) return etf;

    // 우선주
    final tags = <String>[];
    if (ck.endsWith('우') || ck.contains('우선주')) {
      tags.add('preferred');
    }

    return KWNormalizedSecurity(
      market: 'krx',
      ticker: null,
      tags: tags,
    );
  }

  static String? _tryUSLikeTicker(String s) {
    final upper = s.trim().toUpperCase();
    final tickerRe = RegExp(r'^[A-Z]{1,5}(\.[A-Z]+)?$');
    if (tickerRe.hasMatch(upper)) return upper;
    return null;
  }

  static KWNormalizedSecurity? _detectETF(String s) {
    final up = s.toUpperCase();
    if (up.contains('ETF') ||
        up.contains('ETN') ||
        up.startsWith('KODEX') ||
        up.startsWith('TIGER') ||
        up.startsWith('HANARO') ||
        up.startsWith('ARIRANG')) {
      final tags = <String>['etf'];
      if (up.contains('2X') || up.contains('레버리지')) {
        tags.add('leverage');
      }
      if (up.contains('인버스') || up.contains('INV')) {
        tags.add('inverse');
      }
      return KWNormalizedSecurity(market: 'krx', ticker: null, tags: tags);
    }
    return null;
  }

  // ───────────── 5. 코인 정규화 ─────────────
  static const List<String> _cryptoExchangeTokens = [
    'upbit',
    'up-bit',
    '업비트',
    'bithumb',
    '빗썸',
    'binance',
    '바이낸스',
    'gate',
    'okx',
    'bybit',
    'bitget',
    'coinone',
  ];

  static const List<String> _cryptoJunkTails = [
    'mileage',
    '마일리지',
    'point',
    '포인트',
    'eppoint',
    'promo',
    'airdrop',
  ];

  static const List<String> _cryptoSymbolWhitelist = [
    'BTC',
    'ETH',
    'SOL',
    'XRP',
    'DOGE',
    'ADA',
    'BNB',
    'AVAX',
    'TON',
    'USDT',
    'USDC',
    'TRX',
    'MATIC',
    'LINK',
  ];

  static const Map<String, String> _coinAlias = {
    '비트코인': 'BTC',
    'btc': 'BTC',
    '비트': 'BTC',
    '이더리움': 'ETH',
    '이더': 'ETH',
    'eth': 'ETH',
    '솔라나': 'SOL',
    'sol': 'SOL',
    '리플': 'XRP',
    'xrp': 'XRP',
    '도지': 'DOGE',
    '도지코인': 'DOGE',
    'doge': 'DOGE',
    '라이트코인': 'LTC',
    'ltc': 'LTC',
  };

  static String _cleanCryptoRaw(String? raw) {
    if (raw == null) return '';
    var s = raw.trim();

    // 괄호 안에 symbol 이 있는 경우: "이더리움(ETH)"
    final paren = RegExp(r'\(([A-Za-z0-9\-_.]+)\)');
    final m = paren.firstMatch(s);
    if (m != null) {
      return m.group(1)!.trim();
    }

    // KRW-BTC, USDT-SOL
    final dash =
        RegExp(r'^(KRW|USDT|BTC|ETH|USD|USDC)[\-\s/]+', caseSensitive: false);
    s = s.replaceAll(dash, '');

    // 거래소 prefix/tail 제거
    final lower = s.toLowerCase();
    for (final t in _cryptoExchangeTokens) {
      if (lower.startsWith('$t-') || lower.startsWith('${t}_')) {
        s = s.substring(t.length + 1);
        break;
      }
      if (lower.endsWith('-$t') || lower.endsWith('_$t')) {
        s = s.substring(0, s.length - t.length - 1);
        break;
      }
    }

    s = s.replaceAll(RegExp(r'[\s\-_]+'), '');
    return s.trim();
  }

  static bool _isCryptoJunkLike(String original) {
    final ck = compactKey(original);
    if (ck.isEmpty) return true;

    for (final t in _cryptoJunkTails) {
      if (ck.contains(compactKey(t))) return true;
    }

    if (ck.length > 16 && !RegExp(r'[a-z]').hasMatch(ck)) {
      return true;
    }

    return false;
  }

  static KWNormalizedCrypto normalizeCrypto(String? raw) {
    final original = norm(raw);
    final cleaned = _cleanCryptoRaw(original);
    final ck = compactKey(cleaned);

    // 1) 완전 노이즈
    if (_isCryptoJunkLike(original)) {
      final sym = ck.isEmpty ? 'UNK' : cleaned.toUpperCase();
      return KWNormalizedCrypto(symbol: sym, isJunkLike: true);
    }

    // 2) alias
    for (final e in _coinAlias.entries) {
      if (ck == compactKey(e.key)) {
        return KWNormalizedCrypto(symbol: e.value);
      }
    }

    // 3) 화이트리스트
    final up = cleaned.toUpperCase();
    if (_cryptoSymbolWhitelist.contains(up)) {
      return KWNormalizedCrypto(symbol: up);
    }

    // 4) 2~10자 영숫자
    final coinRe = RegExp(r'^[A-Z0-9]{2,10}$');
    if (coinRe.hasMatch(up)) {
      return KWNormalizedCrypto(symbol: up);
    }

    return KWNormalizedCrypto(
      symbol: up.isEmpty ? 'UNK' : up,
      isJunkLike: false,
    );
  }

  // ───────────── 6. 부동산 정규화 ─────────────
  static KWNormalizedRealEstate normalizeRealEstate({
    String? sido,
    String? gu,
    String? dong,
    String? address,
  }) {
    return KWNormalizedRealEstate(
      sido: _normRegion(sido),
      gu: _normRegion(gu),
      dong: _normRegion(dong),
      address: norm(address),
    );
  }

  static String? _normRegion(String? raw) {
    final s = norm(raw);
    if (s.isEmpty) return null;
    if (s == '서울') return '서울특별시';
    if (s == '부산') return '부산광역시';
    if (s == '대구') return '대구광역시';
    if (s == '인천') return '인천광역시';
    if (s == '광주') return '광주광역시';
    if (s == '대전') return '대전광역시';
    if (s == '울산') return '울산광역시';
    return s;
  }

  // ───────────── 7. 전체 한방 엔트리 ─────────────
  ///
  /// Asset 엔티티 한 줄을 이 함수에 그대로 태워서
  /// - schemaKind
  /// - typeName / category
  /// - detail / name
  /// - geo
  /// 전부 먹어버리고 UI축까지 뱉게 한다.
  ///
  static KWNormalizedAsset normalizeAsset({
    String? schemaKind,
    String? rawAssetType,
    String? detail,
    String? name,
    String? category,
    String? sido,
    String? gu,
    String? dong,
    String? address,
  }) {
    // UI 8축 먼저
    final uiKind = mapToUiKind(
      schemaKind: schemaKind,
      fallbackRaw: rawAssetType ?? detail ?? name,
      fallbackCat: category,
    );

    // 구 타입 매핑 (증권/코인/부동산/예금 …)
    final (type, baseCategory) = normalizeAssetType(rawAssetType ?? schemaKind);

    // 부동산
    if (uiKind == KWUiAssetKind.realEstateLand ||
        uiKind == KWUiAssetKind.realEstateBuilding ||
        baseCategory == 'realEstate') {
      final re = normalizeRealEstate(
        sido: sido,
        gu: gu,
        dong: dong,
        address: address ?? detail,
      );
      return KWNormalizedAsset(
        category: 'realEstate',
        type: (uiKind == KWUiAssetKind.realEstateLand) ? 'land' : 'building',
        uiKind: uiKind,
        label: re.address ??
            '${re.sido ?? ''} ${re.gu ?? ''} ${re.dong ?? ''}'.trim(),
        realEstate: re,
      );
    }

    // 증권
    if (uiKind == KWUiAssetKind.securities || baseCategory == 'security') {
      final sec = normalizeSecurity(name ?? detail ?? rawAssetType);
      return KWNormalizedAsset(
        category: 'security',
        type: type,
        uiKind: KWUiAssetKind.securities,
        label: name ?? detail ?? rawAssetType,
        security: sec,
      );
    }

    // 코인
    if (uiKind == KWUiAssetKind.crypto || baseCategory == 'crypto') {
      final c = normalizeCrypto(name ?? detail ?? rawAssetType);
      return KWNormalizedAsset(
        category: 'crypto',
        type: 'digitalAsset',
        uiKind: KWUiAssetKind.crypto,
        label: c.symbol,
        crypto: c,
      );
    }

    // 예금
    if (uiKind == KWUiAssetKind.deposit) {
      return KWNormalizedAsset(
        category: 'deposit',
        type: 'deposit',
        uiKind: KWUiAssetKind.deposit,
        label: detail ?? name ?? rawAssetType,
      );
    }

    // 채무
    if (uiKind == KWUiAssetKind.liability) {
      return KWNormalizedAsset(
        category: 'liability',
        type: 'liability',
        uiKind: KWUiAssetKind.liability,
        label: detail ?? name ?? rawAssetType,
      );
    }

    // 나머지
    return KWNormalizedAsset(
      category: baseCategory,
      type: type,
      uiKind: uiKind,
      label: detail ?? name ?? rawAssetType,
    );
  }

  // ───────────── 8. similarity ─────────────
  static double similarity(String a, String b) {
    final aa = compactKey(a);
    final bb = compactKey(b);
    if (aa.isEmpty || bb.isEmpty) return 0.0;
    final lcsLen = _lcsLength(aa, bb);
    final maxLen = math.max(aa.length, bb.length);
    return lcsLen / maxLen;
  }

  static int _lcsLength(String a, String b) {
    final m = a.length;
    final n = b.length;
    final dp = List.generate(m + 1, (_) => List<int>.filled(n + 1, 0));
    for (var i = 1; i <= m; i++) {
      for (var j = 1; j <= n; j++) {
        if (a[i - 1] == b[j - 1]) {
          dp[i][j] = dp[i - 1][j - 1] + 1;
        } else {
          dp[i][j] = math.max(dp[i - 1][j], dp[i][j - 1]);
        }
      }
    }
    return dp[m][n];
  }
}
