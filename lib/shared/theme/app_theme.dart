import 'package:flutter/material.dart';
import 'dart:ui';

/// K-Whale 앱 테마 (Glassmorphism Enhanced)
///
/// 🎨 컨셉:
/// - 다크 네이비 베이스 (기존 색상 유지)
/// - 시안/틸 포인트
/// - Glassmorphism (반투명 + 블러)
/// - 3D 섀도우 & 글로우 효과
///
/// ✅ 기존 색상 이름/값 유지
/// ✅ Glassmorphism 헬퍼 메서드 추가
/// ✅ Material 3

class AppTheme {
  AppTheme._();

  // ══════════════════════════════════════════════════════════
  // 🎨 Palette (기존 색상 유지)
  // ══════════════════════════════════════════════════════════

  /// Background - Navy
  static const Color navy900 = Color(0xFF0A1D3D); // 전체 배경
  static const Color navy800 = Color(0xFF0F254A); // 카드 / 컨테이너
  static const Color navy700 = Color(0xFF152E5C); // 강조 블록 / hover
  static const Color navy600 = Color(0xFF1A3566);

  /// Cyan/Blue - Main Accents
  static const Color cyan700 = Color(0xFF008BB8);
  static const Color cyan600 = Color(0xFF00A6DB);
  static const Color cyan500 = Color(0xFF00C2FF); // 핵심 강조
  static const Color cyan400 = Color(0xFF45D5FF);
  static const Color cyan300 = Color(0xFF7DE4FF);

  /// Teal - Secondary Accents
  static const Color teal500 = Color(0xFF0078A0);
  static const Color teal300 = Color(0xFF2BA9C7);

  /// Purple - Gradient Support
  static const Color purple600 = Color(0xFF7B3CBD);
  static const Color purple500 = Color(0xFF9B51E0);
  static const Color purple400 = Color(0xFFB571F0);

  /// Orange - Accent
  static const Color orange = Color(0xFFFF9500);

  /// Text Colors
  static const Color textOnDark = Color(0xFFEAF2FF);     // 주요 텍스트
  static const Color textMuted = Color(0xFF98A2B3);      // 보조 텍스트
  static const Color textTertiary = Color(0xFF607493);   // 부가 텍스트
  static const Color textOnLight = Color(0xFF0F172A);

  /// Semantic Colors
  static const Color red = Color(0xFFEF4444);
  static const Color green = Color(0xFF10B981);
  static const Color yellow = Color(0xFFF59E0B);
  static const Color blue = Color(0xFF3B82F6);

  // ══════════════════════════════════════════════════════════
  // 🎭 Glassmorphism Settings
  // ══════════════════════════════════════════════════════════

  /// Border & Effects
  static const Color borderGlass = Color(0x22FFFFFF);    // 반투명 흰색 테두리
  static const Color borderSubtle = Color(0x1AFFFFFF);   // 미묘한 테두리

  /// Shadow & Glow
  static const Color shadowDark = Color(0x40000000);     // 어두운 그림자
  static const Color shadowMedium = Color(0x26000000);   // 중간 그림자
  static const Color glowBlue = Color(0x3300C2FF);       // 블루 글로우
  static const Color glowCyan = Color(0x330078A0);       // 시안 글로우

  /// Glass Opacity
  static const double glassOpacity = 0.6;                // 글래스 투명도
  static const double glassBlur = 10.0;                  // 블러 강도

  // ══════════════════════════════════════════════════════════
  // 🎨 Gradient Presets
  // ══════════════════════════════════════════════════════════

  /// Primary Gradient (Cyan → Cyan Dark)
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [cyan500, cyan700],
  );

  /// Cyan Gradient (Teal → Cyan)
  static const LinearGradient cyanGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [teal500, cyan600],
  );

  /// Glass Gradient (반투명)
  static const LinearGradient glassGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0x22FFFFFF),
      Color(0x05FFFFFF),
    ],
  );

  /// Purple Gradient
  static const LinearGradient purpleGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [purple500, purple600],
  );

  // ══════════════════════════════════════════════════════════
  // 📐 Spacing & Border Radius
  // ══════════════════════════════════════════════════════════

  static const double spacing4 = 4.0;
  static const double spacing8 = 8.0;
  static const double spacing12 = 12.0;
  static const double spacing16 = 16.0;
  static const double spacing20 = 20.0;
  static const double spacing24 = 24.0;
  static const double spacing32 = 32.0;

  static const double radiusSmall = 12.0;
  static const double radiusMedium = 16.0;
  static const double radiusLarge = 24.0;
  static const double radiusXLarge = 28.0;

  // ══════════════════════════════════════════════════════════
  // 🔤 Typography
  // ══════════════════════════════════════════════════════════

  static const String fontFamily = 'SF Pro Display';

  static const TextTheme _baseTextTheme = TextTheme(
    displayLarge: TextStyle(
      fontSize: 32,
      fontWeight: FontWeight.bold,
      letterSpacing: -0.5,
      height: 1.2,
    ),
    displayMedium: TextStyle(
      fontSize: 28,
      fontWeight: FontWeight.bold,
      letterSpacing: -0.5,
      height: 1.2,
    ),
    displaySmall: TextStyle(
      fontSize: 24,
      fontWeight: FontWeight.bold,
      letterSpacing: -0.5,
      height: 1.2,
    ),
    headlineLarge: TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.3,
    ),
    headlineMedium: TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.3,
    ),
    headlineSmall: TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.2,
    ),
    titleLarge: TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.2,
    ),
    titleMedium: TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.1,
    ),
    titleSmall: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
    ),
    bodyLarge: TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w400,
      height: 1.5,
    ),
    bodyMedium: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.5,
    ),
    bodySmall: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 1.5,
    ),
    labelLarge: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    ),
    labelMedium: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    ),
    labelSmall: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    ),
  );

  // ══════════════════════════════════════════════════════════
  // 🌞 Light Theme
  // ══════════════════════════════════════════════════════════

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: cyan500,
      onPrimary: Colors.white,
      primaryContainer: cyan400,
      onPrimaryContainer: Colors.black,
      secondary: teal500,
      onSecondary: Colors.white,
      secondaryContainer: teal300,
      onSecondaryContainer: Colors.black,
      surface: Colors.white,
      surfaceContainerHighest: Color(0xFFF4F6FA),
      onSurface: textOnLight,
      error: red,
      onError: Colors.white,
    );

    final textTheme = _baseTextTheme.apply(
      bodyColor: textOnLight,
      displayColor: textOnLight,
      fontFamily: fontFamily,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      textTheme: textTheme,
      fontFamily: fontFamily,

      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: textOnLight,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: textOnLight,
          fontFamily: fontFamily,
        ),
      ),

      cardTheme: CardThemeData(
        color: scheme.surfaceContainerHighest,
        elevation: 1,
        shadowColor: Colors.black12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
        ),
        margin: EdgeInsets.zero,
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: spacing16,
          vertical: spacing12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
          borderSide: const BorderSide(color: cyan500, width: 2),
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: textMuted),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: cyan500,
          foregroundColor: Colors.white,
          elevation: 1,
          padding: const EdgeInsets.symmetric(
            horizontal: spacing16,
            vertical: spacing12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMedium),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: cyan500, width: 1.5),
          foregroundColor: cyan500,
          padding: const EdgeInsets.symmetric(
            horizontal: spacing16,
            vertical: spacing12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMedium),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: cyan500,
          padding: const EdgeInsets.symmetric(
            horizontal: spacing12,
            vertical: spacing8,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(spacing8),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
          ),
        ),
      ),

      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: cyan500,
      ),

      dividerTheme: const DividerThemeData(
        color: Color(0xFFE5E7EB),
        thickness: 1,
        space: 1,
      ),
    );
  }

  // ══════════════════════════════════════════════════════════
  // 🌙 Dark Theme (메인 테마)
  // ══════════════════════════════════════════════════════════

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      // Primary
      primary: cyan500,
      onPrimary: Colors.black,
      primaryContainer: cyan600,
      onPrimaryContainer: Colors.white,

      // Secondary
      secondary: teal500,
      onSecondary: Colors.white,
      secondaryContainer: navy700,
      onSecondaryContainer: textOnDark,

      // Tertiary (Purple)
      tertiary: purple500,
      onTertiary: Colors.white,
      tertiaryContainer: purple600,
      onTertiaryContainer: purple400,

      // Surface & Background
      surface: navy900,
      surfaceContainerHighest: navy800,
      onSurface: textOnDark,

      // Error
      error: red,
      onError: Colors.white,

      // Outline
      outline: borderGlass,
      outlineVariant: borderSubtle,
    );

    final textTheme = _baseTextTheme.apply(
      bodyColor: textOnDark,
      displayColor: textOnDark,
      fontFamily: fontFamily,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: navy900,
      textTheme: textTheme,
      fontFamily: fontFamily,

      appBarTheme: const AppBarTheme(
        backgroundColor: navy900,
        foregroundColor: textOnDark,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: textOnDark,
          fontFamily: fontFamily,
        ),
      ),

      cardTheme: CardThemeData(
        color: navy800,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
        ),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: navy800.withValues(alpha: 0.5),
        selectedColor: cyan500.withValues(alpha: 0.18),
        side: const BorderSide(color: borderGlass, width: 1),
        labelStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: textOnDark,
          fontFamily: fontFamily,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: spacing12,
          vertical: spacing8,
        ),
        shape: const StadiumBorder(),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: navy800,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: spacing16,
          vertical: spacing12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
          borderSide: const BorderSide(color: cyan500, width: 2),
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: textMuted),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: cyan500,
          foregroundColor: Colors.black,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: spacing16,
            vertical: spacing12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMedium),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: cyan500, width: 1.5),
          foregroundColor: cyan500,
          padding: const EdgeInsets.symmetric(
            horizontal: spacing16,
            vertical: spacing12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMedium),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: cyan400,
          padding: const EdgeInsets.symmetric(
            horizontal: spacing12,
            vertical: spacing8,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSmall),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
          ),
        ),
      ),

      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: cyan500,
      ),

      dividerTheme: const DividerThemeData(
        color: Color(0xFF22355D),
        thickness: 1,
        space: 1,
      ),
    );
  }

  // ══════════════════════════════════════════════════════════
  // 🎨 Helper Methods - Glassmorphism
  // ══════════════════════════════════════════════════════════

  /// Glass Container Decoration
  /// 
  /// 사용법:
  /// ```dart
  /// Container(
  ///   decoration: AppTheme.glassDecoration(),
  ///   child: ...
  /// )
  /// ```
  static BoxDecoration glassDecoration({
    double opacity = 0.6,
    double borderOpacity = 0.2,
    double radius = radiusMedium,
    Color? baseColor,
    Color? borderColor,
  }) {
    return BoxDecoration(
      color: (baseColor ?? navy800).withValues(alpha: opacity),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: borderColor ?? Colors.white.withValues(alpha: borderOpacity),
        width: 1,
      ),
      boxShadow: const [
        BoxShadow(
          color: shadowDark,
          blurRadius: 20,
          offset: Offset(0, 10),
        ),
      ],
    );
  }

  /// Glass 3D Shadow (깊이감)
  /// 
  /// 사용법:
  /// ```dart
  /// Container(
  ///   decoration: BoxDecoration(
  ///     color: navy800,
  ///     borderRadius: BorderRadius.circular(16),
  ///     boxShadow: AppTheme.glass3DShadow(),
  ///   ),
  /// )
  /// ```
  static List<BoxShadow> glass3DShadow({
    Color? glowColor,
  }) {
    return [
      const BoxShadow(
        color: shadowDark,
        blurRadius: 24,
        offset: Offset(0, 12),
        spreadRadius: -4,
      ),
      if (glowColor != null)
        BoxShadow(
          color: glowColor,
          blurRadius: 16,
          offset: const Offset(0, 0),
          spreadRadius: 0,
        ),
    ];
  }

  /// Gradient Button Decoration
  /// 
  /// 사용법:
  /// ```dart
  /// Container(
  ///   decoration: AppTheme.gradientButtonDecoration(),
  ///   child: Material(
  ///     color: Colors.transparent,
  ///     child: InkWell(
  ///       onTap: () {},
  ///       child: Padding(
  ///         padding: EdgeInsets.all(16),
  ///         child: Text('Button'),
  ///       ),
  ///     ),
  ///   ),
  /// )
  /// ```
  static BoxDecoration gradientButtonDecoration({
    Gradient? gradient,
    double radius = radiusMedium,
    Color? glowColor,
  }) {
    return BoxDecoration(
      gradient: gradient ?? primaryGradient,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: glass3DShadow(glowColor: glowColor ?? glowBlue),
    );
  }

  /// Blur Background (BackdropFilter용)
  /// 
  /// 사용법:
  /// ```dart
  /// Stack(
  ///   children: [
  ///     // 배경
  ///     Image.asset('bg.png'),
  ///     // 블러 레이어
  ///     AppTheme.blurBackground(),
  ///     // 컨텐츠
  ///     Center(child: Text('Content')),
  ///   ],
  /// )
  /// ```
  static Widget blurBackground({
    double sigmaX = 10.0,
    double sigmaY = 10.0,
    Color? color,
  }) {
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: sigmaX, sigmaY: sigmaY),
      child: Container(
        color: color ?? navy800.withValues(alpha: 0.3),
      ),
    );
  }
}