// lib/presentation/widgets/common_tile_widget.dart

import 'dart:async';
import 'package:flutter/material.dart';
import '../../shared/theme/app_theme.dart';

/// 🎨 Glassmorphism 컴포넌트 라이브러리 (토털 패키지)
/// 
/// 스크린샷 완벽 구현을 위한 모든 위젯:
/// 
/// **기본 컴포넌트:**
/// - GlassCard (다양한 크기/스타일)
/// - GlassButton (Primary/Secondary/Icon/Text)
/// - SectionGlassCard (섹션 카드)
/// - GlassBadge (태그/배지)
/// 
/// **고급 컴포넌트:**
/// - GlassCarousel (3D 스택 슬라이더)
/// - GlassBottomNav (하단 네비게이션)
/// - GlassTabBar (탭 선택기)
/// - FloatingPriceBar (하단 고정 가격 바)
/// - IconButtonGrid (작은 아이콘 그리드)
/// - ThumbnailGrid (썸네일 그리드)
/// 
/// **보조 컴포넌트:**
/// - PriceTag, QuantityControl
/// - ProductListCard, ImageGlassCard
/// - GradientOverlay

// ══════════════════════════════════════════════════════════
// 📦 Glass Card - 기본 카드 컴포넌트
// ══════════════════════════════════════════════════════════

enum GlassCardSize {
  xs,     // 아이콘 버튼 크기
  small,  // 작은 썸네일
  medium, // 일반 카드
  large,  // 큰 정보 카드
  xl,     // 메인 이미지 카드
}

enum GlassCardStyle {
  normal,     // 기본 glass
  elevated,   // 3D 섀도우 강함
  flat,       // 플랫 (섀도우 없음)
  gradient,   // 그라데이션 배경
  highlighted, // 강조 (파란 테두리)
}

class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.size = GlassCardSize.medium,
    this.style = GlassCardStyle.normal,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.opacity = 0.6,
    this.borderRadius,
    this.gradient,
    this.onTap,
  });

  final Widget child;
  final GlassCardSize size;
  final GlassCardStyle style;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double opacity;
  final double? borderRadius;
  final Gradient? gradient;
  final VoidCallback? onTap;

  double get _defaultPadding {
    switch (size) {
      case GlassCardSize.xs:
        return AppTheme.spacing8;
      case GlassCardSize.small:
        return AppTheme.spacing12;
      case GlassCardSize.medium:
        return AppTheme.spacing16;
      case GlassCardSize.large:
        return AppTheme.spacing20;
      case GlassCardSize.xl:
        return AppTheme.spacing24;
    }
  }

  double get _defaultRadius {
    switch (size) {
      case GlassCardSize.xs:
        return AppTheme.radiusSmall;
      case GlassCardSize.small:
        return AppTheme.radiusSmall;
      case GlassCardSize.medium:
        return AppTheme.radiusMedium;
      case GlassCardSize.large:
        return AppTheme.radiusMedium;
      case GlassCardSize.xl:
        return AppTheme.radiusLarge;
    }
  }

  BoxDecoration get _decoration {
    final radius = borderRadius ?? _defaultRadius;

    switch (style) {
      case GlassCardStyle.normal:
        return BoxDecoration(
          color: AppTheme.navy800.withValues(alpha: opacity),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: AppTheme.borderGlass,
            width: 1,
          ),
          boxShadow: const [
            BoxShadow(
              color: AppTheme.shadowMedium,
              blurRadius: 16,
              offset: Offset(0, 8),
            ),
          ],
        );

      case GlassCardStyle.elevated:
        return BoxDecoration(
          color: AppTheme.navy800.withValues(alpha: opacity),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: AppTheme.borderGlass,
            width: 1,
          ),
          boxShadow: AppTheme.glass3DShadow(),
        );

      case GlassCardStyle.flat:
        return BoxDecoration(
          color: AppTheme.navy800.withValues(alpha: opacity),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: AppTheme.borderGlass,
            width: 1,
          ),
        );

      case GlassCardStyle.gradient:
        return BoxDecoration(
          gradient: gradient ?? AppTheme.primaryGradient,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: AppTheme.borderGlass,
            width: 1,
          ),
          boxShadow: AppTheme.glass3DShadow(glowColor: AppTheme.glowBlue),
        );

      case GlassCardStyle.highlighted:
        return BoxDecoration(
          color: AppTheme.navy800.withValues(alpha: opacity),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: AppTheme.cyan600,
            width: 2,
          ),
          boxShadow: const [
            BoxShadow(
              color: AppTheme.glowBlue,
              blurRadius: 20,
              offset: Offset(0, 0),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Container(
      width: width,
      height: height,
      margin: margin,
      padding: padding ?? EdgeInsets.all(_defaultPadding),
      decoration: _decoration,
      child: child,
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: content,
      );
    }

    return content;
  }
}

// ══════════════════════════════════════════════════════════
// 🔘 Glass Button - 다양한 버튼 스타일
// ══════════════════════════════════════════════════════════

enum GlassButtonSize {
  small,
  medium,
  large,
}

enum GlassButtonType {
  primary,    // 파란 그라데이션
  secondary,  // Glass 테두리
  icon,       // 아이콘만
  text,       // 텍스트만
}

class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.onPressed,
    this.child,
    this.label,
    this.icon,
    this.size = GlassButtonSize.medium,
    this.type = GlassButtonType.primary,
    this.fullWidth = false,
    this.gradient,
  });

  final VoidCallback? onPressed;
  final Widget? child;
  final String? label;
  final IconData? icon;
  final GlassButtonSize size;
  final GlassButtonType type;
  final bool fullWidth;
  final Gradient? gradient;

  EdgeInsetsGeometry get _padding {
    switch (size) {
      case GlassButtonSize.small:
        return type == GlassButtonType.icon
            ? const EdgeInsets.all(AppTheme.spacing8)
            : const EdgeInsets.symmetric(
                horizontal: AppTheme.spacing12,
                vertical: AppTheme.spacing8,
              );
      case GlassButtonSize.medium:
        return type == GlassButtonType.icon
            ? const EdgeInsets.all(AppTheme.spacing12)
            : const EdgeInsets.symmetric(
                horizontal: AppTheme.spacing20,
                vertical: AppTheme.spacing12,
              );
      case GlassButtonSize.large:
        return type == GlassButtonType.icon
            ? const EdgeInsets.all(AppTheme.spacing16)
            : const EdgeInsets.symmetric(
                horizontal: AppTheme.spacing32,
                vertical: AppTheme.spacing16,
              );
    }
  }

  double get _fontSize {
    switch (size) {
      case GlassButtonSize.small:
        return 13;
      case GlassButtonSize.medium:
        return 15;
      case GlassButtonSize.large:
        return 16;
    }
  }

  double get _iconSize {
    switch (size) {
      case GlassButtonSize.small:
        return 18;
      case GlassButtonSize.medium:
        return 20;
      case GlassButtonSize.large:
        return 24;
    }
  }

  BoxDecoration get _decoration {
    switch (type) {
      case GlassButtonType.primary:
        return BoxDecoration(
          gradient: gradient ?? AppTheme.primaryGradient,
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          boxShadow: AppTheme.glass3DShadow(glowColor: AppTheme.glowBlue),
        );

      case GlassButtonType.secondary:
        return BoxDecoration(
          color: AppTheme.navy800.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          border: Border.all(
            color: AppTheme.borderGlass,
            width: 1.5,
          ),
          boxShadow: const [
            BoxShadow(
              color: AppTheme.shadowMedium,
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        );

      case GlassButtonType.icon:
        return BoxDecoration(
          gradient: AppTheme.glassGradient,
          borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
          border: Border.all(
            color: AppTheme.borderGlass,
            width: 1,
          ),
          boxShadow: const [
            BoxShadow(
              color: AppTheme.shadowMedium,
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        );

      case GlassButtonType.text:
        return const BoxDecoration(
          color: Colors.transparent,
        );
    }
  }

  Color get _textColor {
    switch (type) {
      case GlassButtonType.primary:
        return Colors.white;
      case GlassButtonType.secondary:
      case GlassButtonType.icon:
        return AppTheme.textOnDark;
      case GlassButtonType.text:
        return AppTheme.cyan600;
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = child ??
        Row(
          mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: _iconSize, color: _textColor),
              if (label != null) const SizedBox(width: AppTheme.spacing8),
            ],
            if (label != null)
              Text(
                label!,
                style: TextStyle(
                  fontSize: _fontSize,
                  fontWeight: FontWeight.w700,
                  color: _textColor,
                  letterSpacing: 0.2,
                ),
              ),
          ],
        );

    return GestureDetector(
      onTap: onPressed,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: _padding,
        decoration: _decoration,
        child: content,
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════
// 📐 Asymmetric Box - 비대칭 배치용 박스
// ══════════════════════════════════════════════════════════

class AsymmetricGlassBox extends StatelessWidget {
  const AsymmetricGlassBox({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.opacity = 0.6,
    this.borderRadius = AppTheme.radiusMedium,
    this.glowColor,
  });

  final Widget child;
  final double? width;
  final double? height;
  final double opacity;
  final double borderRadius;
  final Color? glowColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppTheme.navy800.withValues(alpha: opacity),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: AppTheme.borderGlass,
          width: 1,
        ),
        boxShadow: AppTheme.glass3DShadow(
          glowColor: glowColor ?? AppTheme.glowBlue,
        ),
      ),
      child: child,
    );
  }
}

// ══════════════════════════════════════════════════════════
// 💰 Price Tag - 가격 표시
// ══════════════════════════════════════════════════════════

class PriceTag extends StatelessWidget {
  const PriceTag({
    super.key,
    required this.price,
    this.currency = '\$',
    this.size = PriceTagSize.medium,
    this.color,
  });

  final String price;
  final String currency;
  final PriceTagSize size;
  final Color? color;

  double get _fontSize {
    switch (size) {
      case PriceTagSize.small:
        return 16;
      case PriceTagSize.medium:
        return 24;
      case PriceTagSize.large:
        return 32;
    }
  }

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        children: [
          TextSpan(
            text: currency,
            style: TextStyle(
              fontSize: _fontSize * 0.6,
              fontWeight: FontWeight.w600,
              color: color ?? AppTheme.cyan600,
              height: 1.2,
            ),
          ),
          TextSpan(
            text: price,
            style: TextStyle(
              fontSize: _fontSize,
              fontWeight: FontWeight.w700,
              color: color ?? AppTheme.textOnDark,
              height: 1.2,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}

enum PriceTagSize {
  small,
  medium,
  large,
}

// ══════════════════════════════════════════════════════════
// 🔢 Quantity Control - 수량 조절 버튼
// ══════════════════════════════════════════════════════════

class QuantityControl extends StatelessWidget {
  const QuantityControl({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 99,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
        border: Border.all(
          color: AppTheme.borderGlass,
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _QuantityButton(
            icon: Icons.remove,
            onPressed: value > min ? () => onChanged(value - 1) : null,
          ),
          Container(
            constraints: const BoxConstraints(minWidth: 40),
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacing12),
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.textOnDark,
              ),
            ),
          ),
          _QuantityButton(
            icon: Icons.add,
            onPressed: value < max ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
  }
}

class _QuantityButton extends StatelessWidget {
  const _QuantityButton({
    required this.icon,
    required this.onPressed,
  });

  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(AppTheme.spacing8),
        child: Icon(
          icon,
          size: 18,
          color: onPressed != null
              ? AppTheme.cyan600
              : AppTheme.textTertiary,
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════
// ❤️ Icon Button - 좋아요/즐겨찾기 등
// ══════════════════════════════════════════════════════════

class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.size = IconButtonSize.medium,
    this.active = false,
    this.activeColor,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final IconButtonSize size;
  final bool active;
  final Color? activeColor;

  double get _padding {
    switch (size) {
      case IconButtonSize.small:
        return AppTheme.spacing8;
      case IconButtonSize.medium:
        return AppTheme.spacing12;
      case IconButtonSize.large:
        return AppTheme.spacing16;
    }
  }

  double get _iconSize {
    switch (size) {
      case IconButtonSize.small:
        return 18;
      case IconButtonSize.medium:
        return 22;
      case IconButtonSize.large:
        return 26;
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveGlowColor = activeColor ?? AppTheme.glowBlue;
    
    return GestureDetector(
      onTap: onPressed,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: EdgeInsets.all(_padding),
        decoration: BoxDecoration(
          gradient: AppTheme.glassGradient,
          borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
          border: Border.all(
            color: active
                ? (activeColor ?? AppTheme.cyan600)
                : AppTheme.borderGlass,
            width: active ? 2 : 1,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: effectiveGlowColor,
                    blurRadius: 16,
                    offset: const Offset(0, 0),
                  ),
                ]
              : null,
        ),
        child: Icon(
          icon,
          size: _iconSize,
          color: active
              ? (activeColor ?? AppTheme.cyan600)
              : AppTheme.textOnDark,
        ),
      ),
    );
  }
}

enum IconButtonSize {
  small,
  medium,
  large,
}

// ══════════════════════════════════════════════════════════
// 🏷️ Badge - 색상/사이즈 태그
// ══════════════════════════════════════════════════════════

class GlassBadge extends StatelessWidget {
  const GlassBadge({
    super.key,
    required this.label,
    this.color,
    this.icon,
  });

  final String label;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spacing12,
        vertical: AppTheme.spacing8,
      ),
      decoration: BoxDecoration(
        color: (color ?? AppTheme.cyan600).withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(100), // pill shape
        border: Border.all(
          color: (color ?? AppTheme.cyan600).withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 14,
              color: color ?? AppTheme.cyan600,
            ),
            const SizedBox(width: AppTheme.spacing4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color ?? AppTheme.cyan600,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════
// 📱 Product Card - 제품 카드 (장바구니 등에서 사용)
// ══════════════════════════════════════════════════════════

class ProductListCard extends StatelessWidget {
  const ProductListCard({
    super.key,
    required this.imageUrl,
    required this.title,
    required this.price,
    this.subtitle,
    this.quantity,
    this.onTap,
    this.onDelete,
  });

  final String imageUrl;
  final String title;
  final String price;
  final String? subtitle;
  final int? quantity;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      size: GlassCardSize.medium,
      style: GlassCardStyle.normal,
      onTap: onTap,
      child: Row(
        children: [
          // 이미지
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: AppTheme.navy700.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
            ),
            child: const Center(
              child: Icon(
                Icons.image_outlined,
                color: AppTheme.textTertiary,
                size: 24,
              ),
            ),
          ),
          const SizedBox(width: AppTheme.spacing12),

          // 텍스트 정보
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textOnDark,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.textMuted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      price,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.cyan600,
                      ),
                    ),
                    if (quantity != null) ...[
                      const Spacer(),
                      Text(
                        'x$quantity',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),

          // 삭제 버튼
          if (onDelete != null) ...[
            const SizedBox(width: AppTheme.spacing8),
            GestureDetector(
              onTap: onDelete,
              behavior: HitTestBehavior.opaque,
              child: const Padding(
                padding: EdgeInsets.all(AppTheme.spacing8),
                child: Icon(
                  Icons.close,
                  size: 18,
                  color: AppTheme.textMuted,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════
// 🎴 Image Card - 큰 이미지 카드 (3D 자전거 같은)
// ══════════════════════════════════════════════════════════

class ImageGlassCard extends StatelessWidget {
  const ImageGlassCard({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.gradient,
    this.onTap,
  });

  final Widget child;
  final double? width;
  final double? height;
  final Gradient? gradient;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          gradient: gradient ?? AppTheme.primaryGradient,
          borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
          border: Border.all(
            color: AppTheme.borderGlass,
            width: 1,
          ),
          boxShadow: AppTheme.glass3DShadow(glowColor: AppTheme.glowBlue),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
          child: child,
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════
// 📊 Section Card - 섹션별 카드 (overview_page의 _SectionCard 대체)
// ══════════════════════════════════════════════════════════

class SectionGlassCard extends StatelessWidget {
  const SectionGlassCard({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.onTap,
  });

  final String? title;
  final Widget? trailing;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      size: GlassCardSize.large,
      style: GlassCardStyle.normal,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null || trailing != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (title != null)
                  Text(
                    title!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textMuted,
                      letterSpacing: 0.5,
                    ),
                  ),
                const Spacer(),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: AppTheme.spacing12),
          ],
          child,
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════
// 🌈 Gradient Overlay - 이미지 위에 그라데이션
// ══════════════════════════════════════════════════════════

class GradientOverlay extends StatelessWidget {
  const GradientOverlay({
    super.key,
    required this.child,
    this.gradient,
  });

  final Widget child;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: gradient ??
                  LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      AppTheme.navy900.withValues(alpha: 0.7),
                    ],
                  ),
            ),
          ),
        ),
      ],
    );
  }
}

// ══════════════════════════════════════════════════════════
// 🎠 Glass Carousel - 3D 스택 슬라이더 (자동 전환)
// ══════════════════════════════════════════════════════════

class GlassCarousel extends StatefulWidget {
  const GlassCarousel({
    super.key,
    required this.items,
    this.height = 300,
    this.autoPlay = true,
    this.autoPlayInterval = const Duration(seconds: 3),
    this.viewportFraction = 0.85,
    this.onPageChanged,
  });

  final List<Widget> items;
  final double height;
  final bool autoPlay;
  final Duration autoPlayInterval;
  final double viewportFraction;
  final ValueChanged<int>? onPageChanged;

  @override
  State<GlassCarousel> createState() => _GlassCarouselState();
}

class _GlassCarouselState extends State<GlassCarousel> {
  late PageController _pageController;
  int _currentPage = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      viewportFraction: widget.viewportFraction,
      initialPage: _currentPage,
    );

    if (widget.autoPlay && widget.items.length > 1) {
      _startAutoPlay();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _startAutoPlay() {
    _timer = Timer.periodic(widget.autoPlayInterval, (timer) {
      if (!mounted) return;

      final nextPage = (_currentPage + 1) % widget.items.length;
      _pageController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: widget.height,
          child: PageView.builder(
            controller: _pageController,
            onPageChanged: (index) {
              setState(() => _currentPage = index);
              widget.onPageChanged?.call(index);
            },
            itemCount: widget.items.length,
            itemBuilder: (context, index) {
              return AnimatedBuilder(
                animation: _pageController,
                builder: (context, child) {
                  double value = 1.0;
                  if (_pageController.position.haveDimensions) {
                    value = _pageController.page! - index;
                    value = (1 - (value.abs() * 0.15)).clamp(0.85, 1.0);
                  }

                  return Center(
                    child: Transform.scale(
                      scale: value,
                      child: Opacity(
                        opacity: value,
                        child: child,
                      ),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.spacing8,
                  ),
                  child: widget.items[index],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppTheme.spacing16),
        // Indicator
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            widget.items.length,
            (index) => Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _currentPage == index
                    ? AppTheme.cyan600
                    : AppTheme.textTertiary.withValues(alpha: 0.3),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ══════════════════════════════════════════════════════════
// 🧭 Glass Bottom Navigation - 하단 네비게이션
// ══════════════════════════════════════════════════════════

class GlassBottomNav extends StatelessWidget {
  const GlassBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<GlassBottomNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800.withValues(alpha: 0.9),
        border: const Border(
          top: BorderSide(color: AppTheme.borderGlass, width: 1),
        ),
        boxShadow: const [
          BoxShadow(
            color: AppTheme.shadowDark,
            blurRadius: 24,
            offset: Offset(0, -8),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spacing16,
            vertical: AppTheme.spacing12,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(
              items.length,
              (index) {
                final item = items[index];
                final isActive = currentIndex == index;

                return GestureDetector(
                  onTap: () => onTap(index),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.spacing16,
                      vertical: AppTheme.spacing8,
                    ),
                    decoration: isActive
                        ? BoxDecoration(
                            gradient: AppTheme.primaryGradient,
                            borderRadius: BorderRadius.circular(
                              AppTheme.radiusSmall,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: AppTheme.glowBlue,
                                blurRadius: 16,
                                offset: Offset(0, 0),
                              ),
                            ],
                          )
                        : null,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          item.icon,
                          size: 24,
                          color: isActive
                              ? Colors.white
                              : AppTheme.textTertiary,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isActive
                                ? Colors.white
                                : AppTheme.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class GlassBottomNavItem {
  const GlassBottomNavItem({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;
}

// ══════════════════════════════════════════════════════════
// 📑 Glass Tab Bar - 탭 선택기 (Specification/Description)
// ══════════════════════════════════════════════════════════

class GlassTabBar extends StatelessWidget {
  const GlassTabBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onTap,
  });

  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
        border: Border.all(
          color: AppTheme.borderGlass,
          width: 1,
        ),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: List.generate(
          tabs.length,
          (index) {
            final isSelected = selectedIndex == index;

            return Expanded(
              child: GestureDetector(
                onTap: () => onTap(index),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppTheme.spacing12,
                  ),
                  decoration: isSelected
                      ? BoxDecoration(
                          gradient: AppTheme.primaryGradient,
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusSmall,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: AppTheme.glowBlue,
                              blurRadius: 12,
                              offset: Offset(0, 0),
                            ),
                          ],
                        )
                      : null,
                  child: Text(
                    tabs[index],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? Colors.white
                          : AppTheme.textMuted,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════
// 💰 Floating Price Bar - 하단 고정 가격 바
// ══════════════════════════════════════════════════════════

class FloatingPriceBar extends StatelessWidget {
  const FloatingPriceBar({
    super.key,
    required this.price,
    required this.buttonLabel,
    required this.onPressed,
    this.currency = '\$',
  });

  final String price;
  final String buttonLabel;
  final VoidCallback onPressed;
  final String currency;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.navy800.withValues(alpha: 0.95),
        border: const Border(
          top: BorderSide(color: AppTheme.borderGlass, width: 1),
        ),
        boxShadow: const [
          BoxShadow(
            color: AppTheme.shadowDark,
            blurRadius: 24,
            offset: Offset(0, -8),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacing16),
          child: Row(
            children: [
              // 가격
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Total Price',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    PriceTag(
                      price: price,
                      currency: currency,
                      size: PriceTagSize.large,
                    ),
                  ],
                ),
              ),
              // 버튼
              GlassButton(
                label: buttonLabel,
                onPressed: onPressed,
                type: GlassButtonType.primary,
                size: GlassButtonSize.large,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════
// 🎯 Icon Button Grid - 작은 아이콘 버튼 그리드
// ══════════════════════════════════════════════════════════

class IconButtonGrid extends StatelessWidget {
  const IconButtonGrid({
    super.key,
    required this.items,
    this.direction = Axis.vertical,
  });

  final List<IconButtonGridItem> items;
  final Axis direction;

  @override
  Widget build(BuildContext context) {
    final buttons = items.map((item) {
      return GlassCard(
        size: GlassCardSize.xs,
        style: GlassCardStyle.normal,
        opacity: 0.5,
        padding: const EdgeInsets.all(AppTheme.spacing12),
        onTap: item.onTap,
        child: Icon(
          item.icon,
          size: 20,
          color: item.isActive ? AppTheme.cyan600 : AppTheme.textOnDark,
        ),
      );
    }).toList();

    if (direction == Axis.vertical) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < buttons.length; i++) ...[
            buttons[i],
            if (i != buttons.length - 1)
              const SizedBox(height: AppTheme.spacing8),
          ],
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < buttons.length; i++) ...[
          buttons[i],
          if (i != buttons.length - 1)
            const SizedBox(width: AppTheme.spacing8),
        ],
      ],
    );
  }
}

class IconButtonGridItem {
  const IconButtonGridItem({
    required this.icon,
    required this.onTap,
    this.isActive = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool isActive;
}

// ══════════════════════════════════════════════════════════
// 🖼️ Thumbnail Grid - 썸네일 그리드 (하단 3개)
// ══════════════════════════════════════════════════════════

class ThumbnailGrid extends StatelessWidget {
  const ThumbnailGrid({
    super.key,
    required this.items,
    this.selectedIndex = 0,
    this.onTap,
  });

  final List<Widget> items;
  final int selectedIndex;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (int i = 0; i < items.length; i++) ...[
          Expanded(
            child: GestureDetector(
              onTap: () => onTap?.call(i),
              child: GlassCard(
                size: GlassCardSize.small,
                style: selectedIndex == i
                    ? GlassCardStyle.highlighted
                    : GlassCardStyle.normal,
                opacity: selectedIndex == i ? 0.8 : 0.5,
                padding: const EdgeInsets.all(AppTheme.spacing8),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: items[i],
                ),
              ),
            ),
          ),
          if (i != items.length - 1)
            const SizedBox(width: AppTheme.spacing8),
        ],
      ],
    );
  }
}