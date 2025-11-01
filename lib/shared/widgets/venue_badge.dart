// ====== shared/widgets/venue_badge.dart ======
import 'package:flutter/material.dart';

import '../../domain/entities/listing_venue.dart';
import '../../shared/theme/app_theme.dart';

class VenueBadge extends StatelessWidget {
  final ListingVenue venue;
  final VenueBadgeSize size;
  final VenueBadgeStyle style;
  final bool showIcon;
  final EdgeInsets? margin;
  final String? overrideLabel;

  const VenueBadge({
    super.key,
    required this.venue,
    this.size = VenueBadgeSize.sm,
    this.style = VenueBadgeStyle.filled,
    this.showIcon = true,
    this.margin,
    this.overrideLabel,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final spec = _specFor(context, venue, cs, size, style);
    final label = overrideLabel ?? _labelShort(venue);

    final children = <Widget>[
      if (showIcon) ...[
        Icon(spec.icon, size: spec.iconSize, color: spec.fg),
        SizedBox(width: spec.gap),
      ],
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.fade,
        softWrap: false,
        style: TextStyle(
          fontSize: spec.fontSize,
          height: 1.0,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          color: spec.fg,
        ),
      ),
    ];

    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: spec.bg,
          borderRadius: BorderRadius.circular(spec.radius),
          border: spec.borderColor == null
              ? null
              : Border.all(color: spec.borderColor!, width: 1),
        ),
        child: Padding(
          padding: spec.innerPadding,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: children,
          ),
        ),
      ),
    );
  }

  // 새 venue(gov, fund) 포함
  static String _labelShort(ListingVenue v) => switch (v) {
        ListingVenue.nasdaq    => 'NASDAQ',
        ListingVenue.nyse      => 'NYSE',
        ListingVenue.amex      => 'AMEX',
        ListingVenue.cboe      => 'CBOE',
        ListingVenue.krx       => 'KRX',
        ListingVenue.crypto    => 'CRYPTO',
        ListingVenue.offmarket => 'OFF',
        ListingVenue.gov       => 'GOV',
        ListingVenue.fund      => 'FUND',
        ListingVenue.unknown   => 'UNKNOWN',
      };
}

enum VenueBadgeSize { xs, sm, md }
enum VenueBadgeStyle { filled, outline, ghost }

class _BadgeSpec {
  final double fontSize;
  final double iconSize;
  final double gap;
  final double radius;
  final Color bg;
  final Color? borderColor;
  final Color fg;
  final EdgeInsets innerPadding;
  final IconData icon;

  _BadgeSpec({
    required this.fontSize,
    required this.iconSize,
    required this.gap,
    required this.radius,
    required this.bg,
    required this.borderColor,
    required this.fg,
    required this.innerPadding,
    required this.icon,
  });
}

_BadgeSpec _specFor(
  BuildContext context,
  ListingVenue venue,
  ColorScheme cs,
  VenueBadgeSize size,
  VenueBadgeStyle style,
) {
  final (brand, icon) = _brandFor(venue, cs);

  final (fs, isz, hpad, vpad, radius, gap) = switch (size) {
    VenueBadgeSize.xs => (10.5, 12.0, 6.0, 3.0, 8.0, 4.0),
    VenueBadgeSize.sm => (12.0, 14.0, 8.0, 4.0, 10.0, 6.0),
    VenueBadgeSize.md => (13.0, 16.0, 10.0, 6.0, 12.0, 6.0),
  };

  late Color bg;
  Color? border;
  late Color fg;

  switch (style) {
    case VenueBadgeStyle.filled:
      final surface = cs.surface;
      bg = _mix(brand, surface, 0.18);
      fg = _bestOn(bg, cs);
      border = _mix(brand, surface, 0.35);
      break;
    case VenueBadgeStyle.outline:
      bg = cs.surface.withValues(alpha: 0.0);
      border = _mix(brand, cs.outline, 0.45);
      fg = brand;
      break;
    case VenueBadgeStyle.ghost:
      bg = brand.withValues(alpha: 0.12);
      border = null;
      fg = _mix(brand, cs.onSurface, 0.20);
      break;
  }

  return _BadgeSpec(
    fontSize: fs,
    iconSize: isz,
    gap: gap,
    radius: radius,
    bg: bg,
    borderColor: border,
    fg: fg,
    innerPadding: EdgeInsets.symmetric(horizontal: hpad, vertical: vpad),
    icon: icon,
  );
}

// gov / fund 색·아이콘 추가
(Color, IconData) _brandFor(ListingVenue v, ColorScheme cs) => switch (v) {
      ListingVenue.nasdaq    => (AppTheme.cyan500, Icons.show_chart),
      ListingVenue.nyse      => (AppTheme.teal500, Icons.show_chart),
      ListingVenue.amex      => (AppTheme.teal300, Icons.show_chart),
      ListingVenue.cboe      => (AppTheme.navy700, Icons.stacked_line_chart),
      ListingVenue.krx       => (AppTheme.cyan600, Icons.stacked_bar_chart),
      ListingVenue.crypto    => (AppTheme.cyan400, Icons.currency_bitcoin),
      ListingVenue.offmarket => (cs.outline, Icons.indeterminate_check_box),
      ListingVenue.gov       => (cs.primary, Icons.account_balance),
      ListingVenue.fund      => (cs.secondary, Icons.savings),
      ListingVenue.unknown   => (cs.outline, Icons.help_outline),
    };

/// A~B 선형 혼합: t=0 → B, t=1 → A
Color _mix(Color a, Color b, double t) {
  final tt = t.clamp(0.0, 1.0);
  final alphaValue = a.a * tt + b.a * (1 - tt);
  final redValue = a.r * tt + b.r * (1 - tt);
  final greenValue = a.g * tt + b.g * (1 - tt);
  final blueValue = a.b * tt + b.b * (1 - tt);

  return const Color.fromARGB(255, 0, 0, 0).withValues(
    alpha: alphaValue,
    red: redValue,
    green: greenValue,
    blue: blueValue,
  );
}

/// Flutter 내장 대비(상대휘도)로 전경색 선택
Color _bestOn(Color bg, ColorScheme cs) {
  final lum = bg.computeLuminance();
  // 밝은 배경이면 어두운 글자, 어두우면 밝은 글자
  return lum > 0.5 ? cs.onSurface : Colors.white;
}
