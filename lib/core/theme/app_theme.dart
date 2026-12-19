import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// University-grade Material 3 design system for ClassTrack.
class AppTheme {
  AppTheme._();

  static const Color primaryNavy = Color(0xFF1A365D);
  static const Color secondaryTeal = Color(0xFF0D9488);
  static const Color acceptedGreen = Color(0xFF15803D);
  static const Color acceptedGreenBg = Color(0xFFDCFCE7);
  static const Color rejectedRed = Color(0xFFB91C1C);
  static const Color rejectedRedBg = Color(0xFFFEE2E2);
  static const Color warningAmber = Color(0xFFB45309);
  static const Color warningAmberBg = Color(0xFFFEF3C7);
  static const Color surfaceLight = Color(0xFFF8FAFC);
  static const Color slateBorder = Color(0xFFE2E8F0);

  /// Clamps font scaling so text adapts cleanly on small phones without
  /// blowing up on wide tablet/desktop/web viewports.
  static double clampedFontSize(num fontSize, ScreenUtil instance) {
    final scale = instance.scaleText.clamp(0.85, 1.2);
    return fontSize * scale;
  }

  /// Responsive theme intended to be built inside [ScreenUtilInit].
  static ThemeData get responsiveLightTheme => _buildTheme(useScreenUtil: true);

  /// Standard non-scaled theme (convenient for isolated widget tests).
  static ThemeData get lightTheme => _buildTheme(useScreenUtil: false);

  static ThemeData _buildTheme({required bool useScreenUtil}) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primaryNavy,
      primary: primaryNavy,
      secondary: secondaryTeal,
      surface: surfaceLight,
      error: rejectedRed,
      brightness: Brightness.light,
    );

    final double cardRadius = useScreenUtil ? 16.r : 16;
    final double cardMarginV = useScreenUtil ? 6.h : 6;
    final double inputRadius = useScreenUtil ? 12.r : 12;
    final double inputPadH = useScreenUtil ? 16.w : 16;
    final double inputPadV = useScreenUtil ? 14.h : 14;
    final double buttonHeight = useScreenUtil ? 50.h.clamp(46.0, 58.0) : 50;
    final double filledHeight = useScreenUtil ? 48.h.clamp(44.0, 56.0) : 48;
    final double buttonFontSize = useScreenUtil ? 16.sp : 16;

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: surfaceLight,
      appBarTheme: const AppBarTheme(
        backgroundColor: primaryNavy,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        elevation: 1,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: const BorderSide(color: slateBorder),
        ),
        margin: EdgeInsets.symmetric(vertical: cardMarginV),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(inputRadius),
        ),
        contentPadding: EdgeInsets.symmetric(
          horizontal: inputPadH,
          vertical: inputPadV,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryNavy,
          foregroundColor: Colors.white,
          minimumSize: Size.fromHeight(buttonHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(inputRadius),
          ),
          textStyle: TextStyle(
            fontSize: buttonFontSize,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: Size.fromHeight(filledHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(inputRadius),
          ),
        ),
      ),
    );
  }
}
