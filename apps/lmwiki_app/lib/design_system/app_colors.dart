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

  /// 页面底色（中性纸白）。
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

  /// 主强调（青绿），只用于当前状态、关键动作与发现标记。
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

  /// Direction C+ 浅色：中性黑白灰 + 克制的青绿色强调。
  ///
  /// 辅助文字保持至少 4.5:1 对比度；不靠降低透明度制造层级。
  static const AppColors light = AppColors(
    paper: Color(0xFFFBFBF8),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF1F1EC),
    ink: Color(0xFF101010),
    inkSecondary: Color(0xFF565650),
    inkTertiary: Color(0xFF6F6F67),
    line: Color(0xFFE4E4DE),
    accent: Color(0xFF0F766E),
    accentSoft: Color(0xFFE6F2F0),
    link: Color(0xFF0B6B63),
    success: Color(0xFF167A4A),
    warning: Color(0xFF8A5200),
    danger: Color(0xFFA52A2A),
    info: Color(0xFF3A5A78),
    unknown: Color(0xFF6B6B64),
    shadow: Color(0x1A000000),
    mediaBackdrop: Color(0xFF101010),
    onMedia: Color(0xFFF5F5F0),
  );

  static const AppColors dark = AppColors(
    paper: Color(0xFF0C0C0D),
    surface: Color(0xFF151516),
    surfaceAlt: Color(0xFF1D1D1F),
    ink: Color(0xFFF3F3EF),
    inkSecondary: Color(0xFFC3C3BA),
    inkTertiary: Color(0xFFA3A39A),
    line: Color(0xFF2B2B2D),
    accent: Color(0xFF5EEAD4),
    accentSoft: Color(0xFF12312E),
    link: Color(0xFF7DE8D8),
    success: Color(0xFF6EE7A8),
    warning: Color(0xFFF6C177),
    danger: Color(0xFFFCA5A5),
    info: Color(0xFF9DB7CE),
    unknown: Color(0xFFA3A39A),
    shadow: Color(0x80000000),
    mediaBackdrop: Color(0xFF050505),
    onMedia: Color(0xFFF3F3EF),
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
