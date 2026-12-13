/// 字体、字号与行高 Token（`docs/DESIGN_SYSTEM.md` 2.3、2.4）。
library;

import 'package:flutter/material.dart';

/// 字体族。中文优先，缺字时回退到系统字体。
///
/// `NotoSansVI` / `NotoSerifVI` 是随包字体（拉丁 + 越南语子集），
/// 放在系统 CJK 字体之后：中文仍用系统字体，越南语与扩展拉丁不会再出现方块。
abstract final class AppFontFamilies {
  /// 界面字体（中英混排）。
  static const List<String> ui = <String>[
    'PingFang SC',
    'Noto Sans SC',
    'Source Han Sans SC',
    'Noto Sans CJK SC',
    'NotoSansVI',
    'sans-serif',
  ];

  /// 正文衬线字体：档案馆气质的主要来源。
  static const List<String> serif = <String>[
    'Songti SC',
    'Noto Serif SC',
    'Source Han Serif SC',
    'Noto Serif CJK SC',
    'STSong',
    'NotoSerifVI',
    'NotoSansVI',
    'serif',
  ];

  /// 数字 / 修订号 / 脚注编号。
  static const List<String> mono = <String>[
    'SF Mono',
    'Roboto Mono',
    'Menlo',
    'NotoSansVI',
    'monospace',
  ];
}

@immutable
class AppTypography extends ThemeExtension<AppTypography> {
  const AppTypography({
    required this.display,
    required this.title,
    required this.heading,
    required this.subheading,
    required this.body,
    required this.bodySerif,
    required this.bodySmall,
    required this.caption,
    required this.micro,
    required this.mono,
  });

  /// 词条标题（H1），26/36。
  final TextStyle display;

  /// 页面标题、H2，22/32。
  final TextStyle title;

  /// 正文 H3，18/28。
  final TextStyle heading;

  /// 正文 H4、卡片标题，16/24。
  final TextStyle subheading;

  /// 正文默认（衬线），17/30。
  final TextStyle body;

  /// 正文黑体变体，供「阅读偏好 → 黑体」使用。
  final TextStyle bodySerif;

  /// 列表副文本，15/24。
  final TextStyle bodySmall;

  /// 元信息、时间，13/20。
  final TextStyle caption;

  /// 标签、角标，11/16。
  final TextStyle micro;

  /// 等宽数字。
  final TextStyle mono;

  static AppTypography standard({Color ink = const Color(0xFF1C1B18)}) {
    TextStyle style(
      double size,
      double lineHeight, {
      FontWeight weight = FontWeight.w400,
      List<String>? family,
      double? letterSpacing,
    }) {
      return TextStyle(
        fontSize: size,
        height: lineHeight / size,
        fontWeight: weight,
        color: ink,
        fontFamily: family?.first,
        fontFamilyFallback: family,
        letterSpacing: letterSpacing,
      );
    }

    final serifBody = style(16, 29, family: AppFontFamilies.serif);
    final sansBody = style(16, 28, family: AppFontFamilies.ui);
    return AppTypography(
      // 词条标题保留编辑式衬线；仍可随阅读偏好切换为黑体。
      display: style(
        25,
        35,
        weight: FontWeight.w600,
        family: AppFontFamilies.serif,
        letterSpacing: -0.2,
      ),
      title: style(26, 34, weight: FontWeight.w600, family: AppFontFamilies.ui),
      heading: style(
        19,
        27,
        weight: FontWeight.w600,
        family: AppFontFamilies.ui,
      ),
      subheading: style(
        16,
        24,
        weight: FontWeight.w500,
        family: AppFontFamilies.ui,
      ),
      body: serifBody,
      bodySerif: sansBody,
      bodySmall: style(14.5, 22, family: AppFontFamilies.ui),
      caption: style(12.5, 19, family: AppFontFamilies.ui),
      micro: style(11.5, 17, family: AppFontFamilies.ui, letterSpacing: 0.05),
      mono: style(11, 17, family: AppFontFamilies.mono),
    );
  }

  /// 换用另一种正文族（阅读偏好）。
  ///
  /// 词条标题跟随选择的正文族：宋体时呈现档案馆式的编辑排版，
  /// 黑体时保持界面一致；设备缺少衬线字体时由系统回退，不影响可读性。
  AppTypography withBodyFamily({required bool serif, required Color ink}) {
    final base = serif
        ? _restyle(bodySerif, ink, AppFontFamilies.serif)
        : _restyle(body, ink, AppFontFamilies.ui);
    return AppTypography(
      display: _restyle(
        display,
        ink,
        serif ? AppFontFamilies.serif : AppFontFamilies.ui,
      ),
      title: _restyle(title, ink, AppFontFamilies.ui),
      heading: _restyle(heading, ink, AppFontFamilies.ui),
      subheading: _restyle(subheading, ink, AppFontFamilies.ui),
      body: base,
      bodySerif: _restyle(serif ? body : bodySerif, ink, null),
      bodySmall: _restyle(bodySmall, ink, AppFontFamilies.ui),
      caption: _restyle(caption, ink, AppFontFamilies.ui),
      micro: _restyle(micro, ink, AppFontFamilies.ui),
      mono: _restyle(mono, ink, AppFontFamilies.mono),
    );
  }

  static TextStyle _restyle(
    TextStyle style,
    Color color,
    List<String>? family,
  ) {
    return style.copyWith(
      color: color,
      fontFamily: family?.first,
      fontFamilyFallback: family,
    );
  }

  @override
  AppTypography copyWith({
    TextStyle? display,
    TextStyle? title,
    TextStyle? heading,
    TextStyle? subheading,
    TextStyle? body,
    TextStyle? bodySerif,
    TextStyle? bodySmall,
    TextStyle? caption,
    TextStyle? micro,
    TextStyle? mono,
  }) {
    return AppTypography(
      display: display ?? this.display,
      title: title ?? this.title,
      heading: heading ?? this.heading,
      subheading: subheading ?? this.subheading,
      body: body ?? this.body,
      bodySerif: bodySerif ?? this.bodySerif,
      bodySmall: bodySmall ?? this.bodySmall,
      caption: caption ?? this.caption,
      micro: micro ?? this.micro,
      mono: mono ?? this.mono,
    );
  }

  @override
  AppTypography lerp(ThemeExtension<AppTypography>? other, double t) {
    if (other is! AppTypography) return this;
    TextStyle mix(TextStyle a, TextStyle b) => TextStyle.lerp(a, b, t)!;
    return AppTypography(
      display: mix(display, other.display),
      title: mix(title, other.title),
      heading: mix(heading, other.heading),
      subheading: mix(subheading, other.subheading),
      body: mix(body, other.body),
      bodySerif: mix(bodySerif, other.bodySerif),
      bodySmall: mix(bodySmall, other.bodySmall),
      caption: mix(caption, other.caption),
      micro: mix(micro, other.micro),
      mono: mix(mono, other.mono),
    );
  }
}

/// 读取当前主题的排版 Token。
extension AppTypographyContext on BuildContext {
  AppTypography get text => Theme.of(this).extension<AppTypography>()!;
}
