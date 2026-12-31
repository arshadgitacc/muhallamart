import 'package:flutter/material.dart';

class PurchoonyColors {
  static const Color canvas = Color(0xFFF7F8F6);
  static const Color surface = Colors.white;
  static const Color brandGreen = Color(0xFF14532D);
  static const Color brandGreenHover = Color(0xFF166534);
  static const Color brandGreenSoft = Color(0xFFECFDF3);
  static const Color shopHeader = Color(0xFF1E293B);
  static const Color ink = Color(0xFF18181B);
  static const Color inkMuted = Color(0xFF52525B);
  static const Color inkSubtle = Color(0xFFA1A1AA);
  static const Color hairline = Color(0xFFE4E4E7);
  static const Color warningBg = Color(0xFFFFFBEB);
  static const Color warningBorder = Color(0xFFF59E0B);
  static const Color warningInk = Color(0xFF92400E);
  static const Color danger = Color(0xFFB91C1C);
}

ThemeData buildPurchoonyTheme() {
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: PurchoonyColors.canvas,
    colorScheme: ColorScheme.fromSeed(
      seedColor: PurchoonyColors.brandGreen,
      primary: PurchoonyColors.brandGreen,
      surface: PurchoonyColors.surface,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: PurchoonyColors.surface,
      foregroundColor: PurchoonyColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: PurchoonyColors.ink,
      ),
    ),
    cardTheme: CardThemeData(
      color: PurchoonyColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: PurchoonyColors.hairline),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: PurchoonyColors.brandGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: PurchoonyColors.brandGreen,
        side: const BorderSide(color: PurchoonyColors.brandGreen),
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      labelStyle: const TextStyle(color: PurchoonyColors.inkMuted, fontSize: 13),
      hintStyle: const TextStyle(color: PurchoonyColors.inkSubtle, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: PurchoonyColors.hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: PurchoonyColors.brandGreen, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: PurchoonyColors.warningBorder),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: PurchoonyColors.warningBorder, width: 1.5),
      ),
    ),
  );
}
