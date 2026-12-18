import 'package:flutter/material.dart';

/// The web's design tokens (apps/web/tailwind.config.ts).
class C {
  static const brand50 = Color(0xFFECFBF7);
  static const brand100 = Color(0xFFD1F5EC);
  static const brand200 = Color(0xFFA6EBDB);
  static const brand300 = Color(0xFF6FD9C3);
  static const brand400 = Color(0xFF2FBFA7);
  static const brand500 = Color(0xFF0D7F72);
  static const brand600 = Color(0xFF0B6B61);
  static const brand700 = Color(0xFF0A584F);
  static const brand900 = Color(0xFF093A35);

  static const ink50 = Color(0xFFF5F6FA);
  static const ink100 = Color(0xFFE9EBF3);
  static const ink200 = Color(0xFFCDD1E1);
  static const ink300 = Color(0xFFA6ACC4);
  static const ink400 = Color(0xFF7A81A0);
  static const ink500 = Color(0xFF565D7D);
  static const ink600 = Color(0xFF3D4360);
  static const ink700 = Color(0xFF2A2E45);
  static const ink800 = Color(0xFF1B1E30);
  static const ink900 = Color(0xFF11121D);

  static const night700 = Color(0xFF1A2A57);
  static const night800 = Color(0xFF122047);
  static const night900 = Color(0xFF0C1733);
  static const gold400 = Color(0xFFFFC94A);

  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red500 = Color(0xFFEF4444);
  static const red600 = Color(0xFFDC2626);
  static const red700 = Color(0xFFB91C1C);
  static const green50 = Color(0xFFECFDF5);
  static const green200 = Color(0xFFA7F3D0);
  static const green500 = Color(0xFF10B981);
  static const green600 = Color(0xFF059669);
  static const green700 = Color(0xFF047857);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber200 = Color(0xFFFDE68A);
  static const amber700 = Color(0xFFB45309);
  static const amber800 = Color(0xFF92400E);

  static const sale = Color(0xFFE8462A);
  static const saleText = Color(0xFFC2361E);

  /// The mint page background of the buyers' site.
  static const page = Color(0xFFF1FAF7);
}

/// "#7c3aed" -> Color
Color hexColor(String? hex, [Color fallback = const Color(0xFF9CA3AF)]) {
  final h = (hex ?? '').replaceFirst('#', '');
  if (h.length != 6) return fallback;
  final v = int.tryParse(h, radix: 16);
  return v == null ? fallback : Color(0xFF000000 | v);
}

ThemeData buildTheme() {
  const font = 'BeVietnamPro';
  final scheme = ColorScheme.fromSeed(
    seedColor: C.brand500,
    primary: C.brand500,
    onPrimary: Colors.white,
    surface: Colors.white,
    error: C.red600,
  );
  OutlineInputBorder border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    useMaterial3: true,
    fontFamily: font,
    colorScheme: scheme,
    scaffoldBackgroundColor: C.page,
    dividerColor: C.ink100,
    textTheme: const TextTheme(
      bodyMedium: TextStyle(fontSize: 14, color: C.ink700, height: 1.45),
      bodyLarge: TextStyle(fontSize: 15, color: C.ink800),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: C.ink900,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: font, fontSize: 17, fontWeight: FontWeight.w800, color: C.ink900),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.ink50,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: const TextStyle(color: C.ink400, fontSize: 14),
      border: border(C.ink200),
      enabledBorder: border(C.ink200),
      disabledBorder: border(C.ink100),
      focusedBorder: border(C.brand500, 1.8),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: C.brand100,
      height: 66,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: font,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: s.contains(WidgetState.selected) ? C.brand600 : C.ink500,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(size: 23, color: s.contains(WidgetState.selected) ? C.brand600 : C.ink500),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: C.ink800),
  );
}
