// ====== core/classifier/symbol_venue_classifier.dart ======
import '../../domain/entities/listing_venue.dart';

/// 심볼 문자열로부터 대략적인 거래소/시장 분류.
/// - 미국: 단순한 틱커 형태(A~Z + 선택적 .A) → 기본 미국 상장 가정
/// - KRX: 숫자 6자리(예: 005930) 또는 .KS/.KQ 흔적
/// - CRYPTO: 콜론 프리픽스(BINANCE:), 슬래시 페어(BTC/USDT), USDT/USDC/… 접미
/// - OFFMARKET: OTC/핑크 등 흔한 힌트
/// - 그 외: unknown
class SymbolVenueClassifier {
  const SymbolVenueClassifier();

  ListingVenue classify(String raw) {
    final s = raw.trim().toUpperCase();

    // 1) CRYPTO 힌트
    if (_looksCrypto(s)) return ListingVenue.crypto;

    // 2) KRX: 숫자 6자리 또는 야후 접미
    if (_looksKRX(s)) return ListingVenue.krx;

    // 3) 미국 OTC/핑크 힌트
    if (_looksOffMarket(s)) return ListingVenue.offmarket;

    // 4) 미국형 심볼(관대한 폴백)
    if (_looksUSTickerShape(s)) {
      // 거래소 세부 구분은 별도 레지스트리로 확장 가능
      return ListingVenue.nasdaq;
    }

    return ListingVenue.unknown;
  }

  bool _looksUSTickerShape(String s) {
    // 예: AAPL, BRK.B
    return RegExp(r'^[A-Z]{1,5}(\.[A-Z])?$').hasMatch(s);
  }

  bool _looksKRX(String s) {
    if (RegExp(r'^\d{6}$').hasMatch(s)) return true;      // 005930
    if (s.endsWith('.KS') || s.endsWith('.KQ')) return true; // 야후 접미
    return false;
  }

  bool _looksCrypto(String s) {
    if (s.contains(':')) return true;                  // BINANCE:BTCUSDT
    if (s.contains('/')) return true;                  // BTC/USDT
    if (RegExp(r'(USDT|USDC|USD|KRW|BTC|ETH)$').hasMatch(s) && s.length > 4) {
      return true;                                     // BTCUSDT, ETHKRW…
    }
    // apewisdom 스타일
    if (s.endsWith('.X')) return true;                 // BTC.X
    return false;
  }

  bool _looksOffMarket(String s) {
    if (s.endsWith('.PK') || s.endsWith('.OTC')) return true;
    if (s.contains('OTC') || s.contains('PINK')) return true;
    return false;
  }
}
