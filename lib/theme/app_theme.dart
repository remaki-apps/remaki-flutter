import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  static const Color primaryColor = Color(0xFF2D5A43); // Botanical sage-forest green
  static const Color primaryDark = Color(0xFF12261C); // Deep botanical green title text
  static const Color accentColor = Color(0xFFE0ECE2); // Soft sage tint
  static const Color backgroundColor = Color(0xFFEEF5EF); // Light botanical sage-cream background
  static const Color cardColor = Colors.white;
  static const Color textPrimary = Color(0xFF12261C);
  static const Color textSecondary = Color(0xFF557061);
  
  static const Color success = Color(0xFF15803D); // Botanical green
  static const Color successBg = Color(0xFFE7F6EC);
  
  static const Color danger = Color(0xFFDC2626); // Crimson red
  static const Color dangerBg = Color(0xFFFDEAEA);

  static const Color brandOrange = Color(0xFFD97706); // Warm amber
  static const Color orangeBg = Color(0xFFFFFBEB);

  static const Color purpleBg = Color(0xFFE5EFE7);

  static ThemeData get lightTheme {
    return ThemeData(
      fontFamily: GoogleFonts.lato().fontFamily,
      primaryColor: primaryColor,
      colorScheme: const ColorScheme.light(
        primary: primaryColor,
        onPrimary: Colors.white,
        surface: Colors.white,
        onSurface: Color(0xFF0F172A),
      ),
      scaffoldBackgroundColor: backgroundColor,
      textTheme: GoogleFonts.latoTextTheme().apply(
        bodyColor: textPrimary,
        displayColor: textPrimary,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: Colors.white,
        elevation: 10,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        headerBackgroundColor: primaryColor,
        headerForegroundColor: Colors.white,
        headerHeadlineStyle: GoogleFonts.lato(
          fontSize: 22,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
        headerHelpStyle: GoogleFonts.lato(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.white70,
        ),
        dayStyle: GoogleFonts.lato(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primaryColor;
          }
          return null;
        }),
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.white;
          }
          return const Color(0xFF0F172A);
        }),
        todayBackgroundColor: WidgetStateProperty.all(const Color(0xFFE0ECE2)),
        todayForegroundColor: WidgetStateProperty.all(primaryColor),
        todayBorder: const BorderSide(color: primaryColor, width: 1.5),
        yearStyle: GoogleFonts.lato(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        yearBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primaryColor;
          }
          return null;
        }),
        yearForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.white;
          }
          return const Color(0xFF0F172A);
        }),
        cancelButtonStyle: TextButton.styleFrom(
          foregroundColor: const Color(0xFF64748B),
          textStyle: GoogleFonts.lato(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        confirmButtonStyle: TextButton.styleFrom(
          foregroundColor: primaryColor,
          textStyle: GoogleFonts.lato(fontWeight: FontWeight.bold, fontSize: 14),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: backgroundColor,
        elevation: 0,
        iconTheme: const IconThemeData(color: primaryDark),
        titleTextStyle: GoogleFonts.lato(
          color: primaryDark,
          fontSize: 22,
          fontWeight: FontWeight.bold,
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        selectedItemColor: primaryColor,
        unselectedItemColor: textSecondary,
        backgroundColor: Colors.white,
        type: BottomNavigationBarType.fixed,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }
}
