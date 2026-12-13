/// 状态的三重表达：文字 + 图标 + 颜色（`docs/DESIGN_SYSTEM.md` 第 3 节）。
///
/// 颜色只做辅助；未知状态一律返回 null，不在界面上编造状态。
library;

import 'package:flutter/material.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import 'app_colors.dart';

@immutable
class StatusVisual {
  const StatusVisual({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  static StatusVisual? ofMediaStatus(MediaStatus status, AppColors colors) {
    return switch (status) {
      MediaStatus.found => StatusVisual(
        label: '发现',
        icon: Icons.check_circle_outline,
        color: colors.success,
      ),
      MediaStatus.partiallyFound => StatusVisual(
        label: '部分发现',
        icon: Icons.contrast,
        color: colors.warning,
      ),
      MediaStatus.lost => StatusVisual(
        label: '丢失',
        icon: Icons.search,
        color: colors.danger,
      ),
      MediaStatus.existenceUnconfirmed => StatusVisual(
        label: '存在性待定',
        icon: Icons.help_outline,
        color: colors.unknown,
      ),
      MediaStatus.nonexistent => StatusVisual(
        label: '不存在',
        icon: Icons.block,
        color: colors.unknown,
      ),
      MediaStatus.unknown => null,
    };
  }

  static StatusVisual? ofSourceStatus(SourceStatus status, AppColors colors) {
    return switch (status) {
      SourceStatus.sourceConfirmed => StatusVisual(
        label: '来源确定',
        icon: Icons.link,
        color: colors.success,
      ),
      SourceStatus.sourcePartiallyConfirmed => StatusVisual(
        label: '部分确定',
        icon: Icons.link,
        color: colors.warning,
      ),
      SourceStatus.sourceUnknown => StatusVisual(
        label: '来源不明',
        icon: Icons.link_off,
        color: colors.unknown,
      ),
      SourceStatus.unknown => null,
    };
  }

  static StatusVisual? ofPageMark(PageMark mark, AppColors colors) {
    return switch (mark) {
      PageMark.drafting => StatusVisual(
        label: '起草中',
        icon: Icons.edit_note,
        color: colors.info,
      ),
      PageMark.needsUpdate => StatusVisual(
        label: '需更新',
        icon: Icons.refresh,
        color: colors.warning,
      ),
      PageMark.needsImprovement => StatusVisual(
        label: '需改进',
        icon: Icons.build_outlined,
        color: colors.warning,
      ),
      PageMark.missingSource => StatusVisual(
        label: '缺少来源',
        icon: Icons.link_off,
        color: colors.warning,
      ),
      PageMark.pending => StatusVisual(
        label: '待处理',
        icon: Icons.schedule,
        color: colors.info,
      ),
      PageMark.protected => StatusVisual(
        label: '受保护',
        icon: Icons.shield_outlined,
        color: colors.unknown,
      ),
      PageMark.unknown => null,
    };
  }

  static StatusVisual? ofMediaType(MediaType type, AppColors colors) {
    if (type == MediaType.unknown) return null;
    return StatusVisual(
      label: type.label,
      icon: mediaTypeIcon(type),
      color: colors.inkSecondary,
    );
  }

  /// 媒体类型图示：用于首页、动态与徽标，让不同类型有可识别的形状。
  static IconData mediaTypeIcon(MediaType type) => switch (type) {
    MediaType.audio => Icons.headphones_outlined,
    MediaType.animation => Icons.animation,
    MediaType.movie => Icons.local_movies_outlined,
    MediaType.series => Icons.live_tv_outlined,
    MediaType.video => Icons.videocam_outlined,
    MediaType.comic => Icons.auto_stories_outlined,
    MediaType.image => Icons.image_outlined,
    MediaType.game => Icons.sports_esports_outlined,
    MediaType.app => Icons.apps,
    MediaType.text => Icons.description_outlined,
    MediaType.other || MediaType.unknown => Icons.insert_drive_file_outlined,
  };
}

/// 一条词条最多展示 3 个徽标（状态、类型、维护标记）。
List<StatusVisual> articleBadges({
  required MediaStatus status,
  required MediaType type,
  required List<String> tags,
  required AppColors colors,
  bool includeType = true,
}) {
  final badges = <StatusVisual>[];
  final statusVisual = StatusVisual.ofMediaStatus(status, colors);
  if (statusVisual != null) badges.add(statusVisual);
  if (includeType) {
    final typeVisual = StatusVisual.ofMediaType(type, colors);
    if (typeVisual != null) badges.add(typeVisual);
  }
  for (final tag in tags) {
    final mark = _markOf(tag);
    if (mark == null) continue;
    final visual = StatusVisual.ofPageMark(mark, colors);
    if (visual != null) badges.add(visual);
    if (badges.length == 3) break;
  }
  return badges.take(3).toList(growable: false);
}

PageMark? _markOf(String tag) {
  return switch (tag) {
    '起草中' => PageMark.drafting,
    '需更新' => PageMark.needsUpdate,
    '需改进' => PageMark.needsImprovement,
    '缺少来源' => PageMark.missingSource,
    '待处理' => PageMark.pending,
    '受保护' => PageMark.protected,
    _ => null,
  };
}
