// lib/core/bridge/app_event.dart
//
// 변경 사항 요약:
// - payload를 불변으로 더 강하게 보장하려고 내부에서 unmodifiableMapView를 유지하는
//   _immutableCopy() 유틸 추가.
//   -> 외부에서 toJson()으로 받은 payload를 수정해도 원본 AppEvent는 안 깨지게.
// - fromJson()에서 타입 안전성/캐스팅 방어 조금 강화.
// - copyWith()도 동일하게 방어.
//
// 나머지 필드/기능 (id/ts/type/timestampUtc 등)은 그대로.

import 'dart:collection';
import 'package:equatable/equatable.dart';
import 'package:uuid/uuid.dart';

typedef Json = Map<String, dynamic>;

class AppEvent extends Equatable {
  /// 고유 ID (UUID v4)
  final String id;

  /// UTC 밀리초 타임스탬프
  final int ts;

  /// 자유형식 페이로드 (불변으로 다뤄야 함)
  final Json payload;

  const AppEvent({
    required this.id,
    required this.ts,
    required this.payload,
  });

  /// 현재 시각(UTC) 기준으로 id/ts 자동 생성
  factory AppEvent.now(Json payload) {
    final nowUtcMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    return AppEvent(
      id: const Uuid().v4(),
      ts: nowUtcMs,
      payload: _immutableCopy(payload),
    );
  }

  /// payload['type'] 편하게 꺼내기
  String? get type {
    final t = payload['type'];
    return (t is String && t.isNotEmpty) ? t : null;
  }

  /// UTC DateTime
  DateTime get timestampUtc =>
      DateTime.fromMillisecondsSinceEpoch(ts, isUtc: true);

  /// 로컬 DateTime (UI에서 사람한테 보여줄 때 유용)
  DateTime get timestampLocal => timestampUtc.toLocal();

  /// 직렬화용 JSON
  Json toJson() => {
        'id': id,
        'ts': ts,
        'payload': Map<String, dynamic>.of(payload),
      };

  /// 역직렬화
  factory AppEvent.fromJson(Json json) {
    final rawPayload = json['payload'];
    // payload가 Map<String,dynamic>이 아니면 빈 맵으로 대체해서 폭발 방지
    final safePayload = (rawPayload is Map<String, dynamic>)
        ? rawPayload
        : <String, dynamic>{};

    return AppEvent(
      id: json['id'] as String,
      ts: json['ts'] is int
          ? json['ts'] as int
          : (json['ts'] as num).toInt(),
      payload: _immutableCopy(safePayload),
    );
  }

  /// 복사본 생성 (immutable 유지)
  AppEvent copyWith({
    String? id,
    int? ts,
    Json? payload,
  }) {
    return AppEvent(
      id: id ?? this.id,
      ts: ts ?? this.ts,
      payload: payload != null ? _immutableCopy(payload) : this.payload,
    );
  }

  @override
  List<Object?> get props => [id, ts, payload];

  @override
  String toString() {
    return 'AppEvent(id:$id type:${type ?? "-"} ts:$ts payload:$payload)';
  }
}

/// 내부에서 사용하는 불변 맵 래핑
/// - payload가 외부에서 mutate돼서 다른 리스너들까지 영향가는 걸 최대한 차단
Json _immutableCopy(Map<String, dynamic> source) {
  // 먼저 shallow copy를 만들고 그걸 UnmodifiableMapView로 감싼다.
  final copied = Map<String, dynamic>.of(source);
  return UnmodifiableMapView<String, dynamic>(copied);
}
