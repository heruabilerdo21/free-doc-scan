import 'package:flutter/material.dart';

class AppTheme {
  static const Color coralPrimary = Color(0xFFFF6B4A);
  static const Color coralDeep = Color(0xFFE84F32);
  static const Color coralSoft = Color(0xFFFF9A7A);

  static const Color sageTop = Color(0xFFCBCBB8);
  static const Color taupeTop = Color(0xFFB59F9E);
  static const Color mauveMid = Color(0xFF967582);
  static const Color roseMid = Color(0xFF836171);
  static const Color plumDark = Color(0xFF2B1A29);
  static const Color plumDeepest = Color(0xFF1A0F1B);

  static const LinearGradient homeBackground = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFFAD9493),
      Color(0xFF94727F),
      Color(0xFF6B4C5D),
      Color(0xFF2A1928),
      Color(0xFF1A0E1B),
    ],
    stops: [0.0, 0.28, 0.55, 0.82, 1.0],
  );

  static const LinearGradient orbBackground = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFFD1D2BE),
      Color(0xFFB5989C),
      Color(0xFF977483),
      Color(0xFFBA9BA3),
      Color(0xFF8F6B7A),
    ],
    stops: [0.0, 0.25, 0.55, 0.80, 1.0],
  );

  static const LinearGradient detailBackground = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFCFD0BC),
      Color(0xFFB19296),
      Color(0xFF9A7786),
      Color(0xFFA98791),
      Color(0xFF886575),
    ],
    stops: [0.0, 0.25, 0.52, 0.78, 1.0],
  );

  static ThemeData buildTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: plumDeepest,
      colorScheme: const ColorScheme.dark(
        primary: coralPrimary,
        secondary: coralSoft,
        surface: Color(0xFF3A2436),
        onSurface: Colors.white,
        onPrimary: Colors.white,
      ),
      fontFamily: 'SF Pro Display',
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
        titleLarge: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        titleMedium: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
        bodyMedium: TextStyle(
          color: Color(0xFFEBE2E6),
        ),
        bodySmall: TextStyle(
          color: Color(0xFFD1C2C8),
        ),
      ),
    );
  }
}
