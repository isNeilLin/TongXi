import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Editorial Salon palette — matches docs/ui/mighty-rabbit.html
class AppColors {
  const AppColors._();

  static const paper = Color(0xFFF6EFE3);
  static const paper2 = Color(0xFFEEE5D3);
  static const paper3 = Color(0xFFE4D9C2);
  static const ink = Color(0xFF1E1A16);
  static const ink2 = Color(0xFF3A322A);
  static const ink3 = Color(0xFF6A5F51);
  static const ink4 = Color(0xFF9A8E7E);
  static const rule = Color(0xFFD6C9AE);
  static const terracotta = Color(0xFFB44A3C);
  static const terracottaDark = Color(0xFF8C3528);
  static const cream = Color(0xFFFAF6EC);
}

class AppTheme {
  const AppTheme._();

  static ThemeData get light {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.paper,
      colorScheme: const ColorScheme.light(
        primary: AppColors.terracotta,
        onPrimary: AppColors.cream,
        secondary: AppColors.ink2,
        onSecondary: AppColors.paper,
        surface: AppColors.paper,
        onSurface: AppColors.ink,
        error: AppColors.terracottaDark,
        onError: AppColors.cream,
      ),
      dividerColor: AppColors.rule,
    );

    final textTheme = GoogleFonts.newsreaderTextTheme(base.textTheme).apply(
      bodyColor: AppColors.ink,
      displayColor: AppColors.ink,
    );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.paper,
        foregroundColor: AppColors.ink,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: GoogleFonts.fraunces(
          fontSize: 18,
          fontWeight: FontWeight.w400,
          color: AppColors.ink,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.paper,
        indicatorColor: Colors.transparent,
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? AppColors.terracotta : AppColors.ink3,
            size: 22,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return GoogleFonts.newsreader(
            fontSize: 11,
            color: selected ? AppColors.terracotta : AppColors.ink3,
            fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
          );
        }),
      ),
    );
  }

  static ThemeData get dark => light; // MVP: single light theme
}
