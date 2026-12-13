/// 词条列表行（`DESIGN_SYSTEM.md` 4.1）。
///
/// 无缩略图：词条没有稳定的代表图，硬塞会造假。
library;

import 'package:flutter/material.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../app_colors.dart';
import '../app_spacing.dart';
import '../app_typography.dart';
import '../status_visual.dart';
import 'badges.dart';
import 'foundation.dart';

class ArticleRow extends StatelessWidget {
  const ArticleRow({
    super.key,
    required this.title,
    required this.onTap,
    this.status = MediaStatus.unknown,
    this.mediaType = MediaType.unknown,
    this.tags = const <String>[],
    this.snippet,
    this.extraBadges = const <StatusVisual>[],
    this.trailing,
    this.showHairline = false,
    this.highlight,
  });

  final String title;
  final VoidCallback onTap;
  final MediaStatus status;
  final MediaType mediaType;
  final List<String> tags;
  final String? snippet;

  /// 搜索关键词：在标题中高亮命中的片段，不改变语义标签。
  final String? highlight;

  /// 额外徽标（如「受限内容」），不改变标签映射结果。
  final List<StatusVisual> extraBadges;
  final Widget? trailing;
  final bool showHairline;

  @override
  Widget build(BuildContext context) {
    final badges = <StatusVisual>[
      ...articleBadges(
        status: status,
        type: mediaType,
        tags: tags,
        colors: context.colors,
      ),
      ...extraBadges,
    ];
    final semanticParts = <String>[
      title,
      for (final badge in badges) badge.label,
    ];
    return Semantics(
      button: true,
      label: semanticParts.join('，'),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.listRowMin,
              ),
              padding: const EdgeInsets.symmetric(
                vertical: AppSpacing.row,
                horizontal: AppSpacing.page,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _TitleText(
                          title: title,
                          highlight: highlight,
                          style: context.text.bodySmall.copyWith(
                            fontWeight: FontWeight.w500,
                            color: context.colors.ink,
                          ),
                          highlightColor: context.colors.accent,
                        ),
                        if (badges.isNotEmpty) ...<Widget>[
                          const SizedBox(height: AppSpacing.xs),
                          BadgeRow(badges: badges),
                        ],
                        if (snippet != null && snippet!.isNotEmpty) ...<Widget>[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            snippet!,
                            style: context.text.caption.copyWith(
                              color: context.colors.inkSecondary,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) ...<Widget>[
                    const SizedBox(width: AppSpacing.md),
                    trailing!,
                  ],
                ],
              ),
            ),
          ),
          if (showHairline) const Hairline(indent: AppSpacing.page),
        ],
      ),
    );
  }
}

/// 标题文本：命中搜索词时只改变颜色，不叠加粗体或背景。
class _TitleText extends StatelessWidget {
  const _TitleText({
    required this.title,
    required this.highlight,
    required this.style,
    required this.highlightColor,
  });

  final String title;
  final String? highlight;
  final TextStyle style;
  final Color highlightColor;

  @override
  Widget build(BuildContext context) {
    final query = highlight?.trim() ?? '';
    if (query.isEmpty) return Text(title, style: style);
    final spans = _spans(title, query);
    if (spans.isEmpty) return Text(title, style: style);
    return Text.rich(TextSpan(style: style, children: spans));
  }

  List<InlineSpan> _spans(String title, String query) {
    final tokens = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((String value) => value.isNotEmpty)
        .toList(growable: false);
    if (tokens.isEmpty) return const <InlineSpan>[];
    final lower = title.toLowerCase();
    final ranges = <(int, int)>[];
    for (final token in tokens) {
      var start = lower.indexOf(token);
      while (start >= 0) {
        ranges.add((start, start + token.length));
        start = lower.indexOf(token, start + token.length);
      }
    }
    if (ranges.isEmpty) return const <InlineSpan>[];
    ranges.sort((a, b) => a.$1.compareTo(b.$1));
    final merged = <(int, int)>[];
    for (final range in ranges) {
      if (merged.isEmpty || range.$1 > merged.last.$2) {
        merged.add(range);
      } else if (range.$2 > merged.last.$2) {
        merged[merged.length - 1] = (merged.last.$1, range.$2);
      }
    }
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final range in merged) {
      if (range.$1 > cursor) {
        spans.add(TextSpan(text: title.substring(cursor, range.$1)));
      }
      spans.add(
        TextSpan(
          text: title.substring(range.$1, range.$2),
          style: TextStyle(color: highlightColor),
        ),
      );
      cursor = range.$2;
    }
    if (cursor < title.length) {
      spans.add(TextSpan(text: title.substring(cursor)));
    }
    return spans;
  }
}
