import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// iOS system colours on a grouped background. What each one means is defined
/// in app_icons.dart.
abstract final class AppColors {
  static const paper = Color(0xFFF2F2F7);
  static const surface = Color(0xFFFFFFFF);
  static const fill = Color(0xFFE5E5EA);
  static const line = Color(0xFFD8D8DC);
  static const ink = Color(0xFF1C1C1E);
  static const hint = Color(0xFF8A8A8E);

  static const blue = Color(0xFF007AFF);
  static const green = Color(0xFF34C759);
  static const orange = Color(0xFFFF9500);
  static const red = Color(0xFFFF3B30);
  static const indigo = Color(0xFF5856D6);
  static const pink = Color(0xFFFF2D55);
  static const teal = Color(0xFF30B0C7);
  static const gray = Color(0xFF8E8E93);

  /// Darker versions, readable as text on white.
  static const blueText = Color(0xFF0062CC);
  static const redText = Color(0xFFD70015);
  static const greenText = Color(0xFF1F7A37);
}

abstract final class AppText {
  /// Bundled: some phones otherwise draw Chinese in a thin serif font.
  static const _fallback = ['NotoSansTC'];

  static const pageTitle = TextStyle(fontSize: 34, fontWeight: FontWeight.w700, height: 1.25);
  static const section = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.4);
  static const body = TextStyle(fontSize: 20, fontWeight: FontWeight.w500, height: 1.35);
  static const detail = TextStyle(fontSize: 16, fontWeight: FontWeight.w500, height: 1.45);
  static const time = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w600,
    height: 1.25,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  static const figure = TextStyle(
    fontSize: 62,
    fontWeight: FontWeight.w700,
    height: 1.1,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

ThemeData buildAppTheme() {
  const scheme = ColorScheme.light(
    primary: AppColors.blue,
    onPrimary: AppColors.surface,
    primaryContainer: AppColors.fill,
    onPrimaryContainer: AppColors.ink,
    secondary: AppColors.blue,
    error: AppColors.redText,
    surface: AppColors.paper,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.ink,
    outline: AppColors.hint,
    outlineVariant: AppColors.line,
    surfaceTint: Colors.transparent,
  );
  const inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
    borderSide: BorderSide.none,
  );

  final base = ThemeData(colorScheme: scheme, fontFamilyFallback: AppText._fallback, splashFactory: NoSplash.splashFactory);
  final title = base.textTheme.titleLarge!.merge(AppText.section).copyWith(color: AppColors.ink);
  final detail = base.textTheme.bodyMedium!.merge(AppText.detail);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.paper,
    highlightColor: AppColors.fill,
    textTheme: base.textTheme
        .copyWith(
          bodyLarge: base.textTheme.bodyLarge!.merge(AppText.body),
          bodyMedium: detail,
          titleMedium: base.textTheme.titleMedium!.merge(AppText.body),
        )
        .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink),
    cupertinoOverrideTheme: CupertinoThemeData(
      primaryColor: AppColors.blue,
      textTheme: CupertinoTextThemeData(
        tabLabelTextStyle: detail.copyWith(height: 1.3),
        dateTimePickerTextStyle: base.textTheme.bodyLarge!.merge(AppText.body).copyWith(fontSize: 22, color: AppColors.ink),
        pickerTextStyle: base.textTheme.bodyLarge!.merge(AppText.body).copyWith(fontSize: 22, color: AppColors.ink),
      ),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 0.5, space: 0.5),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(CupertinoIcons.back, color: AppColors.blue, size: 28),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.paper,
      foregroundColor: AppColors.ink,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: title,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      hintStyle: TextStyle(color: AppColors.hint),
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: inputBorder,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(22))),
      titleTextStyle: title,
      contentTextStyle: detail.copyWith(color: AppColors.ink),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.paper,
      showDragHandle: true,
      dragHandleColor: Color(0xFFC5C5C7),
      constraints: BoxConstraints(maxWidth: 560),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.ink,
      contentTextStyle: detail.copyWith(color: AppColors.surface),
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
    ),
  );
}
