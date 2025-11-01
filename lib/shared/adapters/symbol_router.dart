// ====== shared/adapters/symbol_router.dart ======
import '../../domain/entities/listing_venue.dart';
import '../../shared/utils/symbol_venue_classifier.dart';

/// TradingView / Yahoo 심볼 라우팅 어댑터
///
/// 입력: 자유형 심볼(raw)
/// 출력: venue + tradingView + yahoo
///
/// 정책(v1.1):
/// - KRX
///     TV:  "KRX:<TICKER>"
///     YH:  "<TICKER>.KS" (기본), "<TICKER>.KQ" (코스닥이면)
/// - US (NASDAQ/NYSE/AMEX/CBOE)
///     TV:  "<EX>:<SYMBOL>"  e.g. "NASDAQ:AAPL"
///     YH:  "<SYMBOL>"
/// - CRYPTO
///     TV:  "BINANCE:<BASE>USDT"  (BASE만 뽑혔을 때)
///     YH:  사용 안 함(null)
/// - OFFMARKET
///     TV:  "USOTC:<SYMBOL>"
///     YH:  "<SYMBOL>" (PK, OTC 확장자는 나중에 화면단에서 붙일 수 있음)
/// - GOV / FUND
///     거래소가 아니므로 TV/YH 둘 다 null 로 내려보낸다 (화면단에서 전용 UI)
/// - UNKNOWN
///     전부 null
class SymbolRoute {
  final ListingVenue venue;
  final String? tradingView;
  final String? yahoo;

  const SymbolRoute({
    required this.venue,
    required this.tradingView,
    required this.yahoo,
  });

  SymbolRoute copyWith({
    ListingVenue? venue,
    String? tradingView,
    String? yahoo,
  }) {
    return SymbolRoute(
      venue: venue ?? this.venue,
      tradingView: tradingView ?? this.tradingView,
      yahoo: yahoo ?? this.yahoo,
    );
    }
}

class SymbolRouter {
  final SymbolVenueClassifier _classifier;

  const SymbolRouter({SymbolVenueClassifier? classifier})
      : _classifier = classifier ?? const SymbolVenueClassifier();

  SymbolRoute route(String raw) {
    final s = raw.trim().toUpperCase();
    final venue = _classifier.classify(s);

    switch (venue) {
      // ─────────────────────────────
      // 1) KRX
      // ─────────────────────────────
      case ListingVenue.krx: {
        final t = _extractKRXBase(s);
        if (t == null) {
          return const SymbolRoute(
            venue: ListingVenue.krx,
            tradingView: null,
            yahoo: null,
          );
        }
        final tv = 'KRX:$t';
        // s가 원래 .KQ 였으면 그대로 KQ, 아니면 KS
        final yh = (s.endsWith('.KQ')) ? '$t.KQ' : '$t.KS';
        return SymbolRoute(
          venue: venue,
          tradingView: tv,
          yahoo: yh,
        );
      }

      // ─────────────────────────────
      // 2) 미국계 (NASDAQ/NYSE/AMEX/CBOE)
      // ─────────────────────────────
      case ListingVenue.nasdaq:
      case ListingVenue.nyse:
      case ListingVenue.amex:
      case ListingVenue.cboe: {
        final base = _extractUSBase(s);
        final ex = _tvExForUS(venue);
        final tv = base == null ? null : '$ex:$base';
        final yh = base; // 야후는 그냥 심볼만
        return SymbolRoute(
          venue: venue,
          tradingView: tv,
          yahoo: yh,
        );
      }

      // ─────────────────────────────
      // 3) CRYPTO
      // ─────────────────────────────
      case ListingVenue.crypto: {
        final base = _extractCryptoBase(s);
        if (base == null) {
          return const SymbolRoute(
            venue: ListingVenue.crypto,
            tradingView: null,
            yahoo: null,
          );
        }
        // 기본 거래소는 BINANCE + USDT 페어로 가정
        final tv = 'BINANCE:${base}USDT';
        return SymbolRoute(
          venue: venue,
          tradingView: tv,
          yahoo: null, // 야후는 안 씀
        );
      }

      // ─────────────────────────────
      // 4) OTC / OFFMARKET
      // ─────────────────────────────
      case ListingVenue.offmarket: {
        final base = _extractUSBase(s);
        final tv = base == null ? null : 'USOTC:$base';
        final yh = base;
        return SymbolRoute(
          venue: venue,
          tradingView: tv,
          yahoo: yh,
        );
      }

      // ─────────────────────────────
      // 5) GOV / FUND
      //  - 거래소가 아니니까 라우팅 안 함
      //  - 화면에서 "공공/펀드" 전용 카드로 처리
      // ─────────────────────────────
      case ListingVenue.gov:
      case ListingVenue.fund: {
        return SymbolRoute(
          venue: venue,
          tradingView: null,
          yahoo: null,
        );
      }

      // ─────────────────────────────
      // 6) UNKNOWN
      // ─────────────────────────────
      case ListingVenue.unknown:
        return const SymbolRoute(
          venue: ListingVenue.unknown,
          tradingView: null,
          yahoo: null,
        );
    }
  }

  // ---- internal helpers -------------------------------------------------

  String _tvExForUS(ListingVenue v) => switch (v) {
        ListingVenue.nasdaq => 'NASDAQ',
        ListingVenue.nyse   => 'NYSE',
        ListingVenue.amex   => 'AMEX',
        ListingVenue.cboe   => 'CBOE',
        _ => 'NASDAQ',
      };

  /// 미국 심볼 추출
  /// - 허용: AAPL, BRK.B
  /// - 너무 지저분하면 null
  String? _extractUSBase(String s) {
    final ok = RegExp(r'^[A-Z]{1,5}(\.[A-Z])?$');
    return ok.hasMatch(s) ? s : null;
  }

  /// 한국 심볼 추출
  /// - 6자리 숫자 → 그대로
  /// - XXXXX.KS / XXXXX.KQ → 앞부분만
  String? _extractKRXBase(String s) {
    if (RegExp(r'^\d{6}$').hasMatch(s)) return s; // 005930
    if (s.endsWith('.KS') || s.endsWith('.KQ')) {
      return s.substring(0, s.length - 3);
    }
    return null;
  }

  /// 크립토 base 추출
  /// - BINANCE:BTCUSDT → BTC
  /// - BTC/USDT, BTC-USDT, BTC_USDT → BTC
  /// - BTC.X → BTC
  String? _extractCryptoBase(String s) {
    var x = s;
    final colon = x.indexOf(':');
    if (colon >= 0) {
      x = x.substring(colon + 1); // BINANCE:BTCUSDT → BTCUSDT
    }
    x = x.replaceAll('/', '').replaceAll('-', '').replaceAll('_', '').trim();
    if (x.endsWith('USDT') && x.length > 4) {
      return x.substring(0, x.length - 4); // BTCUSDT → BTC
    }
    if (x.endsWith('.X')) {
      x = x.substring(0, x.length - 2);
    }
    final ok = RegExp(r'^[A-Z0-9]{2,12}$');
    return ok.hasMatch(x) ? x : null;
  }
}
