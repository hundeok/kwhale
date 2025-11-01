// lib/domain/entities/geo_property.dart
//
// GeoProperty (값 객체 / 위치 메타)
// - 부동산/행정구역/지도 마커용 공통 포맷
// - 문자열 주소만 있는 경우부터 좌표+행정코드까지 전부 수용
// - 이번판: adminLevel / tilePrefix / displayName / raw / snake_case bbox 수용
//
// by dorabang 🐸

import 'dart:convert';

class GeoProperty {
  // 0) 표시용 --------------------------------------------------
  final String? displayName;

  // 1) 기본 주소 ------------------------------------------------
  final String? address;
  final String? city;
  final String? region;
  final String? country;
  final String? postalCode;
  final String? parcelId;

  // 2) 한국식 행정 계층 ----------------------------------------
  final String? sido;
  final String? sigungu;
  final String? eupmyeon;
  final String? ri;
  final int? adminLevel;

  // 3) 좌표 ----------------------------------------------------
  final double? lat;
  final double? lng;
  final double? accuracy;

  // 4) 행정/지도 식별자 ----------------------------------------
  final String? locationId;
  final String? sourceLocationCode;
  final String? source;
  final String? tilePrefix;

  // 5) 바운딩 박스 ---------------------------------------------
  /// camelCase / snake_case / 단축(north/south/...) 전부 받음
  final double? bboxNorth;
  final double? bboxSouth;
  final double? bboxEast;
  final double? bboxWest;

  // 6) 원본 blob -----------------------------------------------
  final Map<String, dynamic>? raw;

  const GeoProperty({
    this.displayName,
    this.address,
    this.city,
    this.region,
    this.country,
    this.postalCode,
    this.parcelId,
    this.sido,
    this.sigungu,
    this.eupmyeon,
    this.ri,
    this.adminLevel,
    this.lat,
    this.lng,
    this.accuracy,
    this.locationId,
    this.sourceLocationCode,
    this.source,
    this.tilePrefix,
    this.bboxNorth,
    this.bboxSouth,
    this.bboxEast,
    this.bboxWest,
    this.raw,
  });

  GeoProperty copyWith({
    String? displayName,
    String? address,
    String? city,
    String? region,
    String? country,
    String? postalCode,
    String? parcelId,
    String? sido,
    String? sigungu,
    String? eupmyeon,
    String? ri,
    int? adminLevel,
    double? lat,
    double? lng,
    double? accuracy,
    String? locationId,
    String? sourceLocationCode,
    String? source,
    String? tilePrefix,
    double? bboxNorth,
    double? bboxSouth,
    double? bboxEast,
    double? bboxWest,
    Map<String, dynamic>? raw,
  }) {
    return GeoProperty(
      displayName: displayName ?? this.displayName,
      address: address ?? this.address,
      city: city ?? this.city,
      region: region ?? this.region,
      country: country ?? this.country,
      postalCode: postalCode ?? this.postalCode,
      parcelId: parcelId ?? this.parcelId,
      sido: sido ?? this.sido,
      sigungu: sigungu ?? this.sigungu,
      eupmyeon: eupmyeon ?? this.eupmyeon,
      ri: ri ?? this.ri,
      adminLevel: adminLevel ?? this.adminLevel,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      accuracy: accuracy ?? this.accuracy,
      locationId: locationId ?? this.locationId,
      sourceLocationCode: sourceLocationCode ?? this.sourceLocationCode,
      source: source ?? this.source,
      tilePrefix: tilePrefix ?? this.tilePrefix,
      bboxNorth: bboxNorth ?? this.bboxNorth,
      bboxSouth: bboxSouth ?? this.bboxSouth,
      bboxEast: bboxEast ?? this.bboxEast,
      bboxWest: bboxWest ?? this.bboxWest,
      raw: raw ?? this.raw,
    );
  }

  Map<String, dynamic> toMap() => {
        'displayName': displayName,
        'address': address,
        'city': city,
        'region': region,
        'country': country,
        'postalCode': postalCode,
        'parcelId': parcelId,
        'sido': sido,
        'sigungu': sigungu,
        'eupmyeon': eupmyeon,
        'ri': ri,
        'adminLevel': adminLevel,
        'lat': lat,
        'lng': lng,
        'accuracy': accuracy,
        'locationId': locationId,
        'sourceLocationCode': sourceLocationCode,
        'source': source,
        'tilePrefix': tilePrefix,
        'bboxNorth': bboxNorth,
        'bboxSouth': bboxSouth,
        'bboxEast': bboxEast,
        'bboxWest': bboxWest,
        if (raw != null) 'raw': raw,
      };

  factory GeoProperty.fromMap(Map<String, dynamic> map) {
    Map<String, dynamic>? parseRaw(dynamic v) {
      if (v is Map) {
        return v.map((key, value) => MapEntry(key.toString(), value));
      }
      return null;
    }

    double? pickBbox(Map<String, dynamic> m, List<String> keys) {
      for (final k in keys) {
        final v = m[k];
        if (v != null) {
          final parsed = _d(v);
          if (parsed != null) return parsed;
        }
      }
      return null;
    }

    return GeoProperty(
      displayName: _s(map['displayName'] ?? map['name'] ?? map['label']),
      address: _s(map['address']),
      city: _s(map['city']),
      region: _s(map['region']),
      country: _s(map['country']),
      postalCode: _s(map['postalCode'] ?? map['zip']),
      parcelId: _s(map['parcelId'] ?? map['lot'] ?? map['pnu']),
      sido: _s(map['sido'] ?? map['province']),
      sigungu: _s(map['sigungu'] ?? map['gu'] ?? map['district']),
      eupmyeon: _s(map['eupmyeon'] ?? map['dong'] ?? map['town']),
      ri: _s(map['ri']),
      adminLevel: _i(map['adminLevel'] ?? map['level']),
      lat: _d(map['lat'] ?? map['latitude']),
      lng: _d(map['lng'] ?? map['longitude']),
      accuracy: _d(map['accuracy']),
      locationId: _s(map['locationId'] ?? map['locId']),
      sourceLocationCode:
          _s(map['sourceLocationCode'] ?? map['lawCode'] ?? map['admCode']),
      source: _s(map['source']),
      tilePrefix: _s(map['tilePrefix'] ?? map['tile'] ?? map['tileKey']),
      // camelCase / snake_case / 단축 전부 수용
      bboxNorth: pickBbox(map, ['bboxNorth', 'bbox_north', 'north']),
      bboxSouth: pickBbox(map, ['bboxSouth', 'bbox_south', 'south']),
      bboxEast: pickBbox(map, ['bboxEast', 'bbox_east', 'east']),
      bboxWest: pickBbox(map, ['bboxWest', 'bbox_west', 'west']),
      raw: parseRaw(map['raw']),
    );
  }

  String toJson() => json.encode(toMap());
  factory GeoProperty.fromJson(String s) =>
      GeoProperty.fromMap(json.decode(s) as Map<String, dynamic>);

  @override
  String toString() =>
      'GeoProperty(display:$displayName, addr:$address, locId:$locationId, lat:$lat, lng:$lng, tile:$tilePrefix)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GeoProperty &&
          other.displayName == displayName &&
          other.address == address &&
          other.city == city &&
          other.region == region &&
          other.country == country &&
          other.postalCode == postalCode &&
          other.parcelId == parcelId &&
          other.sido == sido &&
          other.sigungu == sigungu &&
          other.eupmyeon == eupmyeon &&
          other.ri == ri &&
          other.adminLevel == adminLevel &&
          other.lat == lat &&
          other.lng == lng &&
          other.accuracy == accuracy &&
          other.locationId == locationId &&
          other.sourceLocationCode == sourceLocationCode &&
          other.source == source &&
          other.tilePrefix == tilePrefix &&
          other.bboxNorth == bboxNorth &&
          other.bboxSouth == bboxSouth &&
          other.bboxEast == bboxEast &&
          other.bboxWest == bboxWest &&
          _mapEq(other.raw, raw));

  @override
  int get hashCode => Object.hashAll([
        displayName,
        address,
        city,
        region,
        country,
        postalCode,
        parcelId,
        sido,
        sigungu,
        eupmyeon,
        ri,
        adminLevel,
        lat,
        lng,
        accuracy,
        locationId,
        sourceLocationCode,
        source,
        tilePrefix,
        bboxNorth,
        bboxSouth,
        bboxEast,
        bboxWest,
        _mapHash(raw),
      ]);

  // ========= helpers =========================================

  static String? _s(dynamic v) {
    final s = (v ?? '').toString().trim();
    return s.isEmpty ? null : s;
  }

  static double? _d(dynamic v) {
    if (v == null) return null;
    if (v is double) return v;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  static int? _i(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString());
  }

  static bool _mapEq(Map<String, dynamic>? a, Map<String, dynamic>? b) {
    if (identical(a, b)) return true;
    if (a == null && b == null) return true;
    if (a == null || b == null) return false;
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k)) return false;
      if (a[k] != b[k]) return false;
    }
    return true;
  }

  static int _mapHash(Map<String, dynamic>? m) {
    if (m == null) return 0;
    var h = 0;
    m.forEach((k, v) {
      h = Object.hash(h, k, v);
    });
    return h;
  }
}
