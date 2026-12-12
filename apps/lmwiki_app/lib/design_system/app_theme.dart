/// Direction C+ 明暗主题装配（`docs/DESIGN_SYSTEM.md`）。
///
/// 保留 Material 作为基础能力，但视觉全部由自定义 token 与组件决定：
/// 中性黑白灰、青绿色强调、无涟漪、紧凑但可读的移动端排版。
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
          : const Color(0xFF06201D),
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

    ButtonStyle filledStyle() => ButtonStyle(
      backgroundColor: WidgetStatePropertyAll<Color>(colors.ink),
      foregroundColor: WidgetStatePropertyAll<Color>(colors.paper),
      overlayColor: WidgetStatePropertyAll<Color>(
        colors.paper.withValues(alpha: 0.12),
      ),
      minimumSize: const WidgetStatePropertyAll<Size>(
        Size(0, AppSpacing.touchTarget),
      ),
      padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      ),
      shape: const WidgetStatePropertyAll<OutlinedBorder>(
        RoundedRectangleBorder(borderRadius: AppRadius.borderM),
      ),
      textStyle: WidgetStatePropertyAll<TextStyle>(
        base.bodySmall.copyWith(fontWeight: FontWeight.w600),
      ),
      elevation: const WidgetStatePropertyAll<double>(0),
      tapTargetSize: MaterialTapTargetSize.padded,
    );

    ButtonStyle outlinedStyle() => ButtonStyle(
      backgroundColor: WidgetStatePropertyAll<Color>(Colors.transparent),
      foregroundColor: WidgetStatePropertyAll<Color>(colors.ink),
      overlayColor: WidgetStatePropertyAll<Color>(colors.accentSoft),
      minimumSize: const WidgetStatePropertyAll<Size>(
        Size(0, AppSpacing.touchTarget),
      ),
      padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      ),
      side: WidgetStatePropertyAll<BorderSide>(
        BorderSide(color: colors.line),
      ),
      shape: const WidgetStatePropertyAll<OutlinedBorder>(
        RoundedRectangleBorder(borderRadius: AppRadius.borderM),
      ),
      textStyle: WidgetStatePropertyAll<TextStyle>(
        base.bodySmall.copyWith(fontWeight: FontWeight.w600),
      ),
      tapTargetSize: MaterialTapTargetSize.padded,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.paper,
      canvasColor: colors.paper,
      dividerColor: colors.line,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[colors, base],
      splashFactory: NoSplash.splashFactory,
      highlightColor: colors.accentSoft.withValues(alpha: 0.55),
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: AppSpacing.topBar,
        systemOverlayStyle: brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        titleTextStyle: base.heading.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        iconTheme: IconThemeData(color: colors.ink, size: 22),
        actionsIconTheme: IconThemeData(color: colors.ink, size: 22),
      ),
      filledButtonTheme: FilledButtonThemeData(style: filledStyle()),
      outlinedButtonTheme: OutlinedButtonThemeData(style: outlinedStyle()),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll<Color>(colors.accent),
          overlayColor: WidgetStatePropertyAll<Color>(colors.accentSoft),
          minimumSize: const WidgetStatePropertyAll<Size>(
            Size(0, AppSpacing.touchTarget),
          ),
          padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle>(
            base.bodySmall.copyWith(fontWeight: FontWeight.w600),
          ),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll<Color>(colors.ink),
          overlayColor: WidgetStatePropertyAll<Color>(colors.accentSoft),
          minimumSize: const WidgetStatePropertyAll<Size>(
            Size(AppSpacing.touchTarget, AppSpacing.touchTarget),
          ),
          iconSize: const WidgetStatePropertyAll<double>(22),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.line,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.transparent,
        selectedColor: colors.ink,
        disabledColor: colors.surfaceAlt,
        checkmarkColor: colors.paper,
        labelStyle: base.caption.copyWith(color: colors.inkSecondary),
        secondaryLabelStyle: base.caption.copyWith(color: colors.paper),
        side: BorderSide(color: colors.line),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.borderM),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.inkSecondary,
        textColor: colors.ink,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
        ),
        minVerticalPadding: AppSpacing.md,
        minLeadingWidth: 0,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: colors.line,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
        ),
        titleTextStyle: base.heading,
        contentTextStyle: base.bodySmall.copyWith(color: colors.inkSecondary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        hintStyle: base.bodySmall.copyWith(color: colors.inkTertiary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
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
          borderSide: BorderSide(color: colors.accent, width: 1.2),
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
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.borderM),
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
