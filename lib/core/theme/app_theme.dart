import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

abstract final class AppTheme {
  static ThemeData dark() {
    final display = GoogleFonts.plusJakartaSansTextTheme();
    final body = GoogleFonts.interTextTheme();

    final textTheme = body.copyWith(
      displayLarge: display.displayLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -1.6,
        color: AppColors.bone,
        height: 0.95,
      ),
      displayMedium: display.displayMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -1.2,
        color: AppColors.bone,
      ),
      headlineMedium: display.headlineMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.6,
        color: AppColors.bone,
      ),
      titleLarge: display.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        color: AppColors.bone,
      ),
      bodyLarge: body.bodyLarge?.copyWith(
        color: AppColors.mist,
        height: 1.45,
      ),
      bodyMedium: body.bodyMedium?.copyWith(
        color: AppColors.fog,
        height: 1.4,
      ),
      labelLarge: display.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        color: AppColors.bone,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.ink,
      canvasColor: AppColors.ink,
      colorScheme: const ColorScheme.dark(
        surface: AppColors.ink,
        primary: AppColors.ember,
        onPrimary: AppColors.bone,
        secondary: AppColors.live,
        onSurface: AppColors.bone,
      ),
      textTheme: textTheme,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.steel,
        hintStyle: const TextStyle(color: AppColors.fog),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: const TextStyle(color: AppColors.bone),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(AppColors.steel),
          surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: AppColors.steel,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: AppColors.bone),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.steel,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: AppColors.bone,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
        contentTextStyle: TextStyle(color: AppColors.mist),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.asphalt,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: AppColors.asphalt,
      ),
    );
  }
}
