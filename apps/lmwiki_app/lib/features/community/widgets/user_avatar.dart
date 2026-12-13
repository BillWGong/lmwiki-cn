/// 用户头像（官方 `avatar.php`）。
///
/// 有官方地址时按图片策略加载；缺失、失败或离线时用首字母占位，
/// 不请求任何第三方头像服务，也不重试。
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../../bootstrap/app_providers.dart';
import '../../../design_system/app_colors.dart';
import '../../../design_system/app_typography.dart';

class UserAvatar extends ConsumerWidget {
  const UserAvatar({super.key, required this.user, this.size = 36});

  final UserReference user;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 页面有时只给出 userid（头像 img 地址缺失或被裁剪）；官方头像接口
    // 允许用 userid 直接取图。用户名仍绝不用于拼接地址。
    //
    // 官方 `avatar.php` 的 `size=small` 只有 16px，`medium/large` 会 403；
    // 不传 size 时返回 100×100，因此大尺寸头像使用默认地址，避免小图放大。
    final raw = user.userId != null && size >= 48
        ? 'https://www.wikidot.com/avatar.php?userid=${user.userId}'
        : user.avatarUrl ??
              (user.userId == null
                  ? null
                  : 'https://www.wikidot.com/avatar.php?userid=${user.userId}&size=small');
    final uri = raw == null ? null : Uri.tryParse(raw);
    if (uri == null || !MediaPolicy.isAllowed(uri)) {
      return _InitialAvatar(user: user, size: size);
    }
    final loader = ref.watch(mediaLoaderProvider);
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: FutureBuilder<Uint8List>(
          future: loader.load(uri),
          builder: (BuildContext context, AsyncSnapshot<Uint8List> snapshot) {
            final bytes = snapshot.data;
            if (bytes == null) {
              return _InitialAvatar(user: user, size: size);
            }
            return Image.memory(
              bytes,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder:
                  (BuildContext context, Object error, StackTrace? _) {
                    loader.recordDecodeFailure(uri);
                    return _InitialAvatar(user: user, size: size);
                  },
            );
          },
        ),
      ),
    );
  }
}

class _InitialAvatar extends StatelessWidget {
  const _InitialAvatar({required this.user, required this.size});

  final UserReference user;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = initialOf(user.name);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: context.colors.surfaceAlt,
        shape: BoxShape.circle,
        border: Border.all(color: context.colors.line),
      ),
      child: Text(
        initial,
        style: context.text.caption.copyWith(
          color: context.colors.inkSecondary,
          fontSize: (size * 0.42).clamp(11, 20),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// 用户名首字符；中文取首字，拉丁字母大写。
String initialOf(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '?';
  return String.fromCharCode(trimmed.runes.first).toUpperCase();
}
