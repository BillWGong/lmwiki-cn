/// 明暗主题装配（`docs/DESIGN_SYSTEM.md` 2、第 4 节）。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

abstract final class AppTheme {
  static ThemeData light({bool serifBody = true}) =>
      _build(AppColors.light, Brightness.light, serifBody);

  static ThemeData dark({bool serifBody = true}) =>
      _build(AppColors.dark, Brightness.dark, serifBody);

  static ThemeData _build(
    AppColors colors,
    Brightness brightness,
    bool serifBody,
  ) {
    final base = AppTypography.standard(ink: colors.ink)
        .withBodyFamily(serif: serifBody, ink: colors.ink);
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.accent,
      onPrimary: brightness == Brightness.light
          ? Colors.white
          : const Color(0xFF1C1B18),
      secondary: colors.link,
      onSecondary: Colors.white,
      error: colors.danger,
      onError: Colors.white,
      surface: colors.paper,
      onSurface: colors.ink,
      surfaceContainerHighest: colors.surfaceAlt,
      outline: colors.line,
      onSurfaceVariant: colors.inkSecondary,
    );

    final textTheme = TextTheme(
      displayLarge: base.display,
      displayMedium: base.title,
      displaySmall: base.heading,
      titleLarge: base.heading,
      titleMedium: base.subheading,
      titleSmall: base.bodySmall,
      bodyLarge: base.body,
      bodyMedium: base.bodySmall,
      bodySmall: base.caption,
      labelLarge: base.subheading,
      labelMedium: base.caption,
      labelSmall: base.micro,
    ).apply(bodyColor: colors.ink, displayColor: colors.ink);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.paper,
      canvasColor: colors.paper,
      dividerColor: colors.line,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[colors, base],
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: AppSpacing.giant,
        systemOverlayStyle: brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        titleTextStyle: base.subheading.copyWith(
          color: colors.ink,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
        iconTheme: IconThemeData(color: colors.ink, size: 22),
        actionsIconTheme: IconThemeData(color: colors.ink, size: 22),
      ),
      dividerTheme: DividerThemeData(
        color: colors.line,
        thickness: 1,
        space: 1,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith<Color>(
            (Set<WidgetState> states) => states.contains(WidgetState.selected)
                ? colors.accentSoft
                : colors.surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith<Color>(
            (Set<WidgetState> states) => states.contains(WidgetState.selected)
                ? colors.accent
                : colors.inkSecondary,
          ),
          side: WidgetStatePropertyAll<BorderSide>(
            BorderSide(color: colors.line),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle>(base.caption),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.surface,
        selectedColor: colors.accentSoft,
        disabledColor: colors.surfaceAlt,
        checkmarkColor: colors.accent,
        labelStyle: base.caption.copyWith(color: colors.inkSecondary),
        secondaryLabelStyle: base.caption.copyWith(color: colors.accent),
        side: BorderSide(color: colors.line),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.borderS),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xxs,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.inkSecondary,
        textColor: colors.ink,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
        minVerticalPadding: AppSpacing.md,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.l),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceAlt,
        hintStyle: base.bodySmall.copyWith(color: colors.inkTertiary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: AppRadius.borderM,
          borderSide: BorderSide(color: colors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.borderM,
          borderSide: BorderSide(color: colors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.borderM,
          borderSide: BorderSide(color: colors.accent),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.accent,
        selectionColor: colors.accentSoft,
        selectionHandleColor: colors.accent,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.accent,
        linearTrackColor: colors.line,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.ink,
        contentTextStyle: base.bodySmall.copyWith(color: colors.paper),
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.m)),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        textStyle: base.caption.copyWith(color: colors.paper),
        decoration: BoxDecoration(
          color: colors.ink,
          borderRadius: AppRadius.borderS,
        ),
      ),
    );
  }
}
