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
  });

  final String title;
  final VoidCallback onTap;
  final MediaStatus status;
  final MediaType mediaType;
  final List<String> tags;
  final String? snippet;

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
                        Text(
                          title,
                          style: context.text.bodySmall.copyWith(
                            fontWeight: FontWeight.w500,
                            color: context.colors.ink,
                          ),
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
