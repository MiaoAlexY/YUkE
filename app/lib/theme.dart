// 课屿视觉设计系统：色彩、排版与 Material 3 组件主题。

import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  // 品牌海岛青绿
  static const brand = Color(0xFF0E8F82);
  static const brandDark = Color(0xFF096B61);
  static const brandLight = Color(0xFF2EB3A4);
  static const brandSoft = Color(0xFFE6F5F3);
  static const brandBorder = Color(0xFFBBE3DE);

  // 纸感浅底与卡片层次
  static const canvas = Color(0xFFF3F7F6);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceMuted = Color(0xFFEAF1EF);
  static const border = Color(0xFFDCE7E4);

  // 墨色文字层级
  static const ink = Color(0xFF132A2E);
  static const inkSecondary = Color(0xFF4F696D);
  static const inkMuted = Color(0xFF7D9498);

  // 语义与激励色
  static const amber = Color(0xFFF59E0B);
  static const amberSoft = Color(0xFFFFF4DC);
  static const amberInk = Color(0xFF9A5B00);

  static const success = Color(0xFF159960);
  static const successSoft = Color(0xFFE5F7EE);
  static const successBorder = Color(0xFFB4E7CE);

  static const danger = Color(0xFFDC4A4A);
  static const dangerSoft = Color(0xFFFDECEC);
  static const dangerBorder = Color(0xFFF5C2C2);

  // AI 讲解与高亮辅色
  static const ai = Color(0xFF5465D9);
  static const aiSoft = Color(0xFFEEF0FE);
  static const aiBorder = Color(0xFFD4DAFA);

  // 柔和环境阴影
  static const cardShadow = BoxShadow(
    color: Color(0x0D0D3B36),
    blurRadius: 18,
    offset: Offset(0, 6),
  );

  static const brandGlow = BoxShadow(
    color: Color(0x280E8F82),
    blurRadius: 20,
    offset: Offset(0, 8),
  );
}

abstract final class AppTheme {
  static ThemeData light() {
    final base = ColorScheme.fromSeed(
      seedColor: AppColors.brand,
      brightness: Brightness.light,
    );
    final scheme = base.copyWith(
      primary: AppColors.brand,
      onPrimary: Colors.white,
      primaryContainer: AppColors.brandSoft,
      onPrimaryContainer: AppColors.brandDark,
      secondary: const Color(0xFF2A6F7B),
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xFFE5F1F3),
      onSecondaryContainer: const Color(0xFF184952),
      tertiary: AppColors.ai,
      onTertiary: Colors.white,
      tertiaryContainer: AppColors.aiSoft,
      onTertiaryContainer: const Color(0xFF2D398E),
      error: AppColors.danger,
      onError: Colors.white,
      errorContainer: AppColors.dangerSoft,
      onErrorContainer: const Color(0xFF8C1D1D),
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.inkSecondary,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF8FBFA),
      surfaceContainer: AppColors.canvas,
      surfaceContainerHigh: AppColors.surfaceMuted,
      surfaceContainerHighest: const Color(0xFFE2ECE9),
      outline: AppColors.inkMuted,
      outlineVariant: AppColors.border,
    );

    const fontFallback = ['NotoSansSC'];

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.canvas,
      fontFamily: 'NotoSans',
      fontFamilyFallback: fontFallback,
      // 平板与学生使用：放大触控热区
      materialTapTargetSize: MaterialTapTargetSize.padded,
      textTheme: const TextTheme(
        displayMedium: TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: AppColors.ink, letterSpacing: -0.5),
        headlineMedium: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: AppColors.ink, height: 1.3),
        headlineSmall: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink, height: 1.35),
        titleLarge: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: AppColors.ink, height: 1.35),
        titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.ink, height: 1.4),
        titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.inkSecondary, height: 1.4),
        bodyLarge: TextStyle(fontSize: 16, color: AppColors.ink, height: 1.5),
        bodyMedium: TextStyle(fontSize: 14, color: AppColors.inkSecondary, height: 1.5),
        bodySmall: TextStyle(fontSize: 12.5, color: AppColors.inkMuted, height: 1.45),
        labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.ink),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.canvas,
        foregroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        shadowColor: Color(0x14000000),
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'NotoSans',
          fontFamilyFallback: fontFallback,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: AppColors.ink,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: const EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(120, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(
            fontFamily: 'NotoSans',
            fontFamilyFallback: fontFallback,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.ink,
          side: const BorderSide(color: AppColors.border, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(
            fontFamily: 'NotoSans',
            fontFamilyFallback: fontFallback,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.brandDark,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(
            fontFamily: 'NotoSans',
            fontFamilyFallback: fontFallback,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        hintStyle: const TextStyle(color: AppColors.inkMuted),
        labelStyle: const TextStyle(color: AppColors.inkSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border, width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.brand, width: 2),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.surfaceMuted),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return AppColors.brandSoft;
            return AppColors.surface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return AppColors.brandDark;
            return AppColors.inkSecondary;
          }),
          side: WidgetStateProperty.all(const BorderSide(color: AppColors.border)),
          shape: WidgetStateProperty.all(RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
          textStyle: WidgetStateProperty.all(const TextStyle(
            fontFamily: 'NotoSans',
            fontFamilyFallback: fontFallback,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          )),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.brandSoft,
        side: const BorderSide(color: AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: const TextStyle(
          fontFamily: 'NotoSans',
          fontFamilyFallback: fontFallback,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.ink,
        ),
        checkmarkColor: AppColors.brandDark,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: AppColors.brand,
        linearTrackColor: AppColors.surfaceMuted,
        linearMinHeight: 8,
        borderRadius: BorderRadius.circular(99),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        contentTextStyle: const TextStyle(
          fontFamily: 'NotoSans',
          fontFamilyFallback: fontFallback,
          color: Colors.white,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1, space: 1),
    );
  }
}
