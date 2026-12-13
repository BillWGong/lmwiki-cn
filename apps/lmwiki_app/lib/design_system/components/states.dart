/// 状态视图：加载、空、错误、离线（`DESIGN_SYSTEM.md` 4.3、4.4）。
///
/// 不使用全屏错误插画；文案具体、可执行，不写「暂无数据」。
library;

import 'package:flutter/material.dart';

import '../../app/app_errors.dart';
import '../app_colors.dart';
import '../app_motion.dart';
import '../app_spacing.dart';
import '../app_typography.dart';

/// 顶部离线条：32pt 高，可点击查看同步状态。
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, this.onTap, this.text = '离线 · 显示已缓存内容'});

  final VoidCallback? onTap;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      button: onTap != null,
      label: text,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: AppSpacing.offlineBar,
          width: double.infinity,
          color: context.colors.accentSoft,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
          alignment: Alignment.centerLeft,
          child: Row(
            children: <Widget>[
              Icon(
                Icons.cloud_off_outlined,
                size: 15,
                color: context.colors.accent,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  text,
                  style: context.text.caption.copyWith(
                    color: context.colors.ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 骨架行：搜索中显示 3 行，不显示转圈。
class SkeletonRows extends StatefulWidget {
  const SkeletonRows({super.key, this.rows = 3});

  final int rows;

  @override
  State<SkeletonRows> createState() => _SkeletonRowsState();
}

class _SkeletonRowsState extends State<SkeletonRows>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.skeleton,
  );

  @override
  void initState() {
    super.initState();
    _controller.repeat(reverse: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppMotion.continuousAnimationsEnabled(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animate = AppMotion.continuousAnimationsEnabled(context);
    return Semantics(
      label: '正在加载',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? child) {
          final opacity = animate ? 0.5 + _controller.value * 0.3 : 0.6;
          return Opacity(opacity: opacity, child: child);
        },
        child: Column(
          children: <Widget>[
            for (var i = 0; i < widget.rows; i++)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                  vertical: AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _bar(context, widthFactor: i.isEven ? 0.62 : 0.48),
                    const SizedBox(height: AppSpacing.sm),
                    _bar(context, widthFactor: 0.3, height: 10),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _bar(
    BuildContext context, {
    required double widthFactor,
    double height = 14,
  }) {
    return FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFactor,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: context.colors.surfaceAlt,
          borderRadius: AppRadius.borderS,
        ),
      ),
    );
  }
}

/// 空状态：图标 32 + 主张 + 可执行提示 + 可选按钮。
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.hint,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  final IconData icon;
  final String title;
  final String? hint;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.xxxl,
          AppSpacing.page,
          AppSpacing.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.surfaceAlt,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: colors.inkSecondary),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(title, style: context.text.subheading),
            if (hint != null) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              Text(
                hint!,
                style: context.text.caption.copyWith(
                  color: colors.inkSecondary,
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
            if (secondaryActionLabel != null && onSecondaryAction != null)
              TextButton(
                onPressed: onSecondaryAction,
                child: Text(secondaryActionLabel!),
              ),
          ],
        ),
      ),
    );
  }
}

/// 区域内联错误：文字 + 「重试」。
class ErrorInline extends StatelessWidget {
  const ErrorInline({
    super.key,
    required this.error,
    this.onRetry,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.page,
      vertical: AppSpacing.xxl,
    ),
  });

  final Object error;
  final VoidCallback? onRetry;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.error_outline, size: 18, color: context.colors.danger),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  userMessageFor(error),
                  style: context.text.bodySmall.copyWith(
                    color: context.colors.inkSecondary,
                  ),
                ),
              ),
            ],
          ),
          if (onRetry != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            TextButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ],
      ),
    );
  }
}
