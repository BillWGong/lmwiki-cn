/// 用户名 + 头像的统一入口。
///
/// 任何页面（词条署名、论坛帖子、成员列表）都复用本组件；
/// 没有官方主页地址时只显示纯文本，不伪造可点击状态（UP-2）。
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../../design_system/app_colors.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';
import '../../../navigation/routes.dart';
import 'user_avatar.dart';

class UserMention extends StatelessWidget {
  const UserMention({
    super.key,
    required this.user,
    this.showAvatar = true,
    this.avatarSize = 20,
    this.style,
    this.suffix,
  });

  final UserReference user;
  final bool showAvatar;
  final double avatarSize;
  final TextStyle? style;

  /// 用户名后的附加信息（如时间）；不参与点击。
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final nameStyle = (style ?? context.text.caption).copyWith(
      color: user.hasProfileLink
          ? context.colors.accent
          : context.colors.inkSecondary,
      fontWeight: FontWeight.w500,
    );
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (showAvatar) ...<Widget>[
          UserAvatar(user: user, size: avatarSize),
          const SizedBox(width: AppSpacing.xs),
        ],
        Flexible(
          child: Text(
            user.name,
            style: nameStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (suffix != null && suffix!.isNotEmpty) ...<Widget>[
          const SizedBox(width: AppSpacing.xs),
          Text(
            suffix!,
            style: context.text.micro.copyWith(
              color: context.colors.inkTertiary,
            ),
          ),
        ],
      ],
    );

    if (!user.hasProfileLink) return content;
    return Semantics(
      button: true,
      label: '查看 ${user.name} 的资料',
      child: InkWell(
        borderRadius: BorderRadius.circular(avatarSize),
        onTap: () => openUserProfile(context, user),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: content,
        ),
      ),
    );
  }
}

/// 打开公开用户资料页。只传上游给出的地址，不从用户名拼接。
void openUserProfile(BuildContext context, UserReference user) {
  if (!user.hasProfileLink) return;
  context.push(
    AppRoutes.user(
      name: user.name,
      profileUrl: user.profileUrl,
      avatarUrl: user.avatarUrl,
    ),
  );
}
