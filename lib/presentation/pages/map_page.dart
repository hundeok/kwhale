import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart';        // kwMapPinsProvider, KwMapQueryParams
import '../../core/common/kw_types.dart';        // GeoPin
import '../../data/constants/index_keys.dart';   // tileZoomDefault
import '../../shared/theme/app_theme.dart';

/// 맵 탭
///
/// 역할:
/// - 현재 뷰포트 bbox (min/max lat,lng)와 줌, 타입필터를 KwMapQueryParams로 묶어서
///   kwMapPinsProvider(...) 호출
/// - 반환된 GeoPin[]을 커스텀 페인터로 찍어줌
/// - 우상단에 줌 컨트롤, 하단에 필터 카드
///
/// 실제 맵 SDK 없이 네이비톤 캔버스 위에 그리기 때문에
/// 아직은 위/경도 → 화면좌표 매핑을 임의로 하고 있음.
class MapPage extends ConsumerStatefulWidget {
  const MapPage({super.key});

  @override
  ConsumerState<MapPage> createState() => _MapPageState();
}

class _MapPageState extends ConsumerState<MapPage> {
  // 러프한 "현재 화면 bbox" (형식: minLat,minLng,maxLat,maxLng)
  double _minLat = 37.40;
  double _minLng = 126.80;
  double _maxLat = 37.70;
  double _maxLng = 127.10;

  // 줌 레벨 (기본 tileZoomDefault에서 ±3만 허용)
  int _zoom = tileZoomDefault;

  // 필터할 자산 타입. null이면 전체.
  // 예: 'realEstate', 'crypto', 등 repo/queryMapByBBox에서 이해 가능한 키
  String? _filterType;

  void _zoomIn() {
    setState(() {
      _zoom = math.min(_zoom + 1, tileZoomDefault + 3);
    });
    _invalidatePins();
  }

  void _zoomOut() {
    setState(() {
      _zoom = math.max(_zoom - 1, tileZoomDefault - 3);
    });
    _invalidatePins();
  }

  void _setFilter(String? nextType) {
    setState(() {
      _filterType = nextType;
    });
    _invalidatePins();
  }

  void _invalidatePins() {
    // family provider는 파라미터 값까지 포함해서 invalidate 해야 한다.
    final params = KwMapQueryParams(
      _minLat,
      _minLng,
      _maxLat,
      _maxLng,
      zoom: _zoom,
      typeName: _filterType,
    );
    ref.invalidate(kwMapPinsProvider(params));
  }

  @override
  Widget build(BuildContext context) {
    final params = KwMapQueryParams(
      _minLat,
      _minLng,
      _maxLat,
      _maxLng,
      zoom: _zoom,
      typeName: _filterType,
    );

    final pinsAsync = ref.watch(kwMapPinsProvider(params));
    final t = Theme.of(context);

    return Container(
      color: t.scaffoldBackgroundColor,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 120), // bottom nav 공간
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ─────────────────────────────
          // 지도 본체
          // ─────────────────────────────
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                color: AppTheme.navy800,
                child: Stack(
                  children: [
                    // 네이비 지도 "베이스 레이어"
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _FakeMapPainter(),
                      ),
                    ),

                    // 핀 레이어
                    Positioned.fill(
                      child: pinsAsync.when(
                        data: (pins) => CustomPaint(
                          painter: _PinsPainter(
                            pins: pins,
                            colorMain: AppTheme.cyan400,
                            colorAlt: AppTheme.cyan700,
                          ),
                        ),
                        loading: () => const Center(
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppTheme.cyan400,
                          ),
                        ),
                        error: (e, st) => Center(
                          child: Text(
                            'Map load error\n$e',
                            style: t.textTheme.bodySmall?.copyWith(
                              color: AppTheme.red,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ),

                    // 줌 컨트롤 플로팅 (우상단)
                    Positioned(
                      right: 12,
                      top: 12,
                      child: Column(
                        children: [
                          _MiniRoundBtn(
                            icon: Icons.add,
                            onTap: _zoomIn,
                          ),
                          const SizedBox(height: 8),
                          _MiniRoundBtn(
                            icon: Icons.remove,
                            onTap: _zoomOut,
                          ),
                        ],
                      ),
                    ),

                    // 줌 레벨 디버그 (좌상단)
                    Positioned(
                      left: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.navy700.withOpacity(0.8),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppTheme.navy600,
                            width: 1,
                          ),
                        ),
                        child: Text(
                          'zoom $_zoom',
                          style: t.textTheme.labelSmall?.copyWith(
                            color: AppTheme.textOnDark,
                            fontWeight: FontWeight.w500,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // ─────────────────────────────
          // 하단 필터 카드
          // ─────────────────────────────
          _SectionCard(
            title: 'Filter',
            trailing: const Icon(
              Icons.expand_more,
              size: 18,
              color: AppTheme.textMuted,
            ),
            child: Row(
              children: [
                // 현재 필터 표시
                Expanded(
                  child: Text(
                    _filterType == null ? 'All assets' : _filterType!,
                    style: t.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textOnDark,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),

                // Real Estate 필터
                _ChipButton(
                  label: 'Real Estate',
                  active: _filterType == 'realEstate' ||
                      _filterType == 'building' ||
                      _filterType == 'land',
                  onTap: () => _setFilter('realEstate'),
                ),
                const SizedBox(width: 8),

                // Crypto 필터
                _ChipButton(
                  label: 'Crypto',
                  active: _filterType == 'crypto' ||
                      _filterType == 'digitalAsset',
                  onTap: () => _setFilter('crypto'),
                ),
                const SizedBox(width: 8),

                // All reset
                _ChipButton(
                  label: 'All',
                  active: _filterType == null,
                  onTap: () => _setFilter(null),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// 내부 전용 공통 UI (MapPage 한정 버전)
// ─────────────────────────────────────────────

/// 카드 래퍼 (필터 등)
class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.navy700,
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 20,
            spreadRadius: -10,
            offset: Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title.trim().isNotEmpty || trailing != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (title.trim().isNotEmpty)
                  Text(
                    title,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                const Spacer(),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}

/// 필터 칩 버튼 (Real Estate / Crypto / All)
class _ChipButton extends StatelessWidget {
  const _ChipButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = active ? AppTheme.cyan500 : AppTheme.navy700;
    final fg = active ? AppTheme.navy900 : AppTheme.textOnDark;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
        ),
      ),
    );
  }
}

/// 지도 우상단 동그란 줌 버튼 (+/-)
class _MiniRoundBtn extends StatelessWidget {
  const _MiniRoundBtn({
    required this.icon,
    required this.onTap,
  });

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppTheme.navy700.withOpacity(0.8),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppTheme.navy600,
            width: 1,
          ),
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          color: AppTheme.textOnDark,
          size: 18,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Map painters
// ─────────────────────────────────────────────

/// 네이비 배경 + grid + 간이 도로 → "지도 느낌" 페인터
class _FakeMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // 배경
    final bgPaint = Paint()..color = AppTheme.navy800;
    canvas.drawRect(Offset.zero & size, bgPaint);

    // 격자
    final gridPaint = Paint()
      ..color = AppTheme.navy700
      ..strokeWidth = 1;

    // 28px 간격 가로/세로 라인
    for (double x = 0; x < size.width; x += 28) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // 구불구불 도로 라인
    final roadPaint = Paint()
      ..color = AppTheme.navy600
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final p = Path();
    p.moveTo(size.width * 0.1, size.height * 0.2);
    p.cubicTo(
      size.width * 0.2,
      size.height * 0.1,
      size.width * 0.4,
      size.height * 0.3,
      size.width * 0.5,
      size.height * 0.25,
    );
    p.cubicTo(
      size.width * 0.7,
      size.height * 0.15,
      size.width * 0.8,
      size.height * 0.5,
      size.width * 0.9,
      size.height * 0.55,
    );
    canvas.drawPath(p, roadPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// GeoPin[]을 화면에 찍는 페인터
///
/// 현재는 위/경도를 실제 투영계로 변환하지 않고,
/// lat/lng를 난수처럼 섞어 pseudo position으로 뿌린다.
/// (데모 단계용)
///
/// - totalValuation > 1e9 (10억 가정) ⇒ 별 모양 강조
/// - 그 이하 ⇒ 작은 점
class _PinsPainter extends CustomPainter {
  _PinsPainter({
    required this.pins,
    required this.colorMain,
    required this.colorAlt,
  });

  final List<GeoPin> pins;
  final Color colorMain;
  final Color colorAlt;

  @override
  void paint(Canvas canvas, Size size) {
    for (final pin in pins) {
      // 위/경도로 pseudo 위치 산출 (임시)
      final fx = (pin.lat * 999999 % 1).abs();
      final fy = (pin.lng * 777777 % 1).abs();
      final dx = fx * size.width;
      final dy = fy * size.height;

      final isBig = pin.totalValuation > 1000000000; // >10억 강조
      if (isBig) {
        _drawStar(
          canvas,
          Offset(dx, dy),
          radius: 7,
          color: colorAlt,
        );
      } else {
        final paint = Paint()
          ..color = colorMain
          ..style = PaintingStyle.fill;
        canvas.drawCircle(Offset(dx, dy), 5, paint);
      }
    }
  }

  void _drawStar(
    Canvas c,
    Offset center, {
    required double radius,
    required Color color,
  }) {
    const spikes = 5;
    final outerR = radius;
    final innerR = radius * 0.5;
    final step = math.pi / spikes;

    double rot = -math.pi / 2;
    final path = Path()
      ..moveTo(
        center.dx + math.cos(rot) * outerR,
        center.dy + math.sin(rot) * outerR,
      );

    for (int i = 0; i < spikes; i++) {
      rot += step;
      path.lineTo(
        center.dx + math.cos(rot) * innerR,
        center.dy + math.sin(rot) * innerR,
      );
      rot += step;
      path.lineTo(
        center.dx + math.cos(rot) * outerR,
        center.dy + math.sin(rot) * outerR,
      );
    }
    path.close();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    c.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PinsPainter oldDelegate) {
    if (oldDelegate.pins.length != pins.length) return true;
    if (oldDelegate.colorMain != colorMain) return true;
    if (oldDelegate.colorAlt != colorAlt) return true;
    return false;
  }
}
