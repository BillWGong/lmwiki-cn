/// 颜色 Token（`docs/DESIGN_SYSTEM.md` 2.1、2.2）。
///
/// 所有界面颜色必须经由 [AppColors] 取得，禁止在 widget 中写十六进制常量。
library;

import 'package:flutter/material.dart';

@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.paper,
    required this.surface,
    required this.surfaceAlt,
    required this.ink,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.line,
    required this.accent,
    required this.accentSoft,
    required this.link,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.unknown,
    required this.shadow,
    required this.mediaBackdrop,
    required this.onMedia,
  });

  /// 页面底色（暖白，像纸）。
  final Color paper;

  /// 卡片 / 浮层。
  final Color surface;

  /// 次级区块、代码块底。
  final Color surfaceAlt;

  /// 正文主色。
  final Color ink;

  /// 次要文字、元信息。
  final Color inkSecondary;

  /// 提示、时间戳。
  final Color inkTertiary;

  /// 分隔线、边框。
  final Color line;

  /// 主强调（朱砂），只用于当前状态、关键动作与发现标记。
  final Color accent;

  /// 强调的浅底。
  final Color accentSoft;

  /// 链接。
  final Color link;

  /// 「发现」状态。
  final Color success;

  /// 「部分发现」「需更新」。
  final Color warning;

  /// 「丢失」「受限」。
  final Color danger;

  /// 中性提示。
  final Color info;

  /// 未知状态。
  final Color unknown;

  /// 浮层阴影色。
  final Color shadow;

  /// 视频/音频等媒体区域的深色底。
  final Color mediaBackdrop;

  /// 媒体底上的文字与图标。
  final Color onMedia;

  static const AppColors light = AppColors(
    paper: Color(0xFFFAF8F4),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF2EEE7),
    ink: Color(0xFF1C1B18),
    inkSecondary: Color(0xFF5A564E),
    inkTertiary: Color(0xFF7A7468),
    line: Color(0xFFE2DCD2),
    accent: Color(0xFF9E3B32),
    accentSoft: Color(0xFFF3E4E1),
    link: Color(0xFF1F5C8B),
    success: Color(0xFF2F6B4F),
    warning: Color(0xFF8A5A12),
    danger: Color(0xFF8C2B2B),
    info: Color(0xFF3A5A78),
    unknown: Color(0xFF6B6862),
    shadow: Color(0x1F000000),
    mediaBackdrop: Color(0xFF1F1D1A),
    onMedia: Color(0xFFF3EFE7),
  );

  static const AppColors dark = AppColors(
    paper: Color(0xFF141312),
    surface: Color(0xFF1C1B19),
    surfaceAlt: Color(0xFF232120),
    ink: Color(0xFFEDE9E2),
    inkSecondary: Color(0xFFB4AEA3),
    inkTertiary: Color(0xFF9A9488),
    line: Color(0xFF3A3530),
    accent: Color(0xFFD4736A),
    accentSoft: Color(0xFF31201E),
    link: Color(0xFF7FB0D8),
    success: Color(0xFF7FB79A),
    warning: Color(0xFFD6A45C),
    danger: Color(0xFFD98A86),
    info: Color(0xFF8FAEC7),
    unknown: Color(0xFF9A948A),
    shadow: Color(0x80000000),
    mediaBackdrop: Color(0xFF0F0E0D),
    onMedia: Color(0xFFEDE9E2),
  );

  @override
  AppColors copyWith({
    Color? paper,
    Color? surface,
    Color? surfaceAlt,
    Color? ink,
    Color? inkSecondary,
    Color? inkTertiary,
    Color? line,
    Color? accent,
    Color? accentSoft,
    Color? link,
    Color? success,
    Color? warning,
    Color? danger,
    Color? info,
    Color? unknown,
    Color? shadow,
    Color? mediaBackdrop,
    Color? onMedia,
  }) {
    return AppColors(
      paper: paper ?? this.paper,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      ink: ink ?? this.ink,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkTertiary: inkTertiary ?? this.inkTertiary,
      line: line ?? this.line,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      link: link ?? this.link,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      info: info ?? this.info,
      unknown: unknown ?? this.unknown,
      shadow: shadow ?? this.shadow,
      mediaBackdrop: mediaBackdrop ?? this.mediaBackdrop,
      onMedia: onMedia ?? this.onMedia,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      paper: mix(paper, other.paper),
      surface: mix(surface, other.surface),
      surfaceAlt: mix(surfaceAlt, other.surfaceAlt),
      ink: mix(ink, other.ink),
      inkSecondary: mix(inkSecondary, other.inkSecondary),
      inkTertiary: mix(inkTertiary, other.inkTertiary),
      line: mix(line, other.line),
      accent: mix(accent, other.accent),
      accentSoft: mix(accentSoft, other.accentSoft),
      link: mix(link, other.link),
      success: mix(success, other.success),
      warning: mix(warning, other.warning),
      danger: mix(danger, other.danger),
      info: mix(info, other.info),
      unknown: mix(unknown, other.unknown),
      shadow: mix(shadow, other.shadow),
      mediaBackdrop: mix(mediaBackdrop, other.mediaBackdrop),
      onMedia: mix(onMedia, other.onMedia),
    );
  }
}

/// 读取当前主题的颜色 Token。
extension AppColorsContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}
