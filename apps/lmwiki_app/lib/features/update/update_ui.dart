/// 应用内更新弹窗、更新日志渲染与启动自动提示宿主（ADR 0033）。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import 'update_controller.dart';
import 'update_models.dart';

/// 轻量 Markdown 渲染：只支持标题、列表、引用、代码块与粗体/行内代码，
/// 不解析 HTML，避免把服务器下发的日志当作可执行内容。
class ReleaseNotesView extends StatelessWidget {
  const ReleaseNotesView({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    final children = <Widget>[];
    var inCode = false;
    final paragraph = <String>[];

    void flushParagraph() {
      if (paragraph.isEmpty) return;
      final joined = paragraph.join('\n').trim();
      if (joined.isNotEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _InlineText(joined, style: context.text.bodySmall),
          ),
        );
      }
      paragraph.clear();
    }

    for (final raw in lines) {
      final line = raw.trimRight();
      final trimmed = line.trim();
      if (trimmed.startsWith('```')) {
        flushParagraph();
        inCode = !inCode;
        continue;
      }
      if (inCode) {
        children.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: AppSpacing.xs),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              borderRadius: BorderRadius.circular(AppRadius.s),
            ),
            child: Text(
              line,
              style: context.text.mono.copyWith(
                fontSize: 12,
                color: colors.inkSecondary,
              ),
            ),
          ),
        );
        continue;
      }
      if (trimmed.isEmpty) {
        flushParagraph();
        continue;
      }
      if (trimmed.startsWith('#')) {
        flushParagraph();
        final level = trimmed.indexOf(' ');
        final heading = level > 0 ? trimmed.substring(level + 1).trim() : '';
        if (heading.isNotEmpty) {
          children.add(
            Padding(
              padding: const EdgeInsets.only(
                top: AppSpacing.xs,
                bottom: AppSpacing.xs,
              ),
              child: Text(
                heading,
                style: context.text.subheading,
              ),
            ),
          );
        }
        continue;
      }
      if (trimmed.startsWith('- ') ||
          trimmed.startsWith('* ') ||
          trimmed.startsWith('• ')) {
        flushParagraph();
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: 14,
                  child: Text(
                    '•',
                    style: context.text.bodySmall.copyWith(
                      color: colors.inkTertiary,
                    ),
                  ),
                ),
                Expanded(
                  child: _InlineText(
                    trimmed.substring(2).trim(),
                    style: context.text.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }
      final numbered = RegExp(r'^(\d+)[.)]\s+(.*)$').firstMatch(trimmed);
      if (numbered != null) {
        flushParagraph();
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: 20,
                  child: Text(
                    '${numbered.group(1)}.',
                    style: context.text.caption.copyWith(
                      color: colors.inkTertiary,
                    ),
                  ),
                ),
                Expanded(
                  child: _InlineText(
                    numbered.group(2)!,
                    style: context.text.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }
      if (trimmed.startsWith('> ')) {
        flushParagraph();
        children.add(
          Container(
            margin: const EdgeInsets.only(bottom: AppSpacing.xs),
            padding: const EdgeInsets.only(left: AppSpacing.sm),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: colors.line, width: 2)),
            ),
            child: _InlineText(
              trimmed.substring(2).trim(),
              style: context.text.bodySmall.copyWith(
                color: colors.inkSecondary,
              ),
            ),
          ),
        );
        continue;
      }
      paragraph.add(line);
    }
    flushParagraph();
    if (children.isEmpty) {
      return Text(
        '本次更新未提供文字说明。',
        style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}

class _InlineText extends StatelessWidget {
  const _InlineText(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    final pattern = RegExp(r'(\*\*[^*]+\*\*|`[^`]+`)');
    var index = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > index) {
        spans.add(TextSpan(text: text.substring(index, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: context.text.mono.copyWith(fontSize: 12),
          ),
        );
      }
      index = match.end;
    }
    if (index < text.length) {
      spans.add(TextSpan(text: text.substring(index)));
    }
    return Text.rich(TextSpan(style: style, children: spans));
  }
}

/// 启动后非阻塞检查更新，并在有新版本时弹出更新弹窗。
class UpdatePromptHost extends ConsumerStatefulWidget {
  const UpdatePromptHost({
    super.key,
    required this.child,
    required this.navigatorKey,
  });

  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;

  @override
  ConsumerState<UpdatePromptHost> createState() => _UpdatePromptHostState();
}

class _UpdatePromptHostState extends ConsumerState<UpdatePromptHost>
    with WidgetsBindingObserver {
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // 不阻塞首屏：控制器内部等待设置加载后再决定是否发起自动检查。
      unawaited(ref.read(updateControllerProvider.notifier).autoCheck());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(updateControllerProvider.notifier).handleAppResumed());
    }
  }

  Future<void> _openPrompt() async {
    if (_dialogOpen) return;
    final state = ref.read(updateControllerProvider);
    if (state.phase != UpdatePhase.available || state.release == null) return;
    final navigator = widget.navigatorKey.currentState;
    if (navigator == null) return;
    _dialogOpen = true;
    ref.read(updateControllerProvider.notifier).markPrompted();
    try {
      await showDialog<void>(
        context: navigator.context,
        barrierDismissible: false,
        builder: (BuildContext context) =>
            const UpdateDialog(allowSkip: true),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<UpdateState>(updateControllerProvider, (
      UpdateState? previous,
      UpdateState next,
    ) {
      if (next.autoPrompt && next.phase == UpdatePhase.available) {
        unawaited(_openPrompt());
      }
    });
    return widget.child;
  }
}

/// C+ 设计体系下的更新弹窗：稍后、跳过当前版本、下载进度、取消、重试与安装引导。
class UpdateDialog extends ConsumerWidget {
  const UpdateDialog({super.key, this.allowSkip = true});

  final bool allowSkip;

  Future<void> _close(BuildContext context, WidgetRef ref) async {
    ref.read(updateControllerProvider.notifier).dismissPrompt();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(updateControllerProvider);
    final controller = ref.read(updateControllerProvider.notifier);
    final release = state.release;
    final colors = context.colors;
    if (release == null) return const SizedBox.shrink();

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xxl,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(AppRadius.nav),
            border: Border.all(color: colors.line),
            boxShadow: <BoxShadow>[
              BoxShadow(color: colors.shadow, blurRadius: 24, offset: const Offset(0, 8)),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.xl,
                  AppSpacing.xl,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      switch (state.phase) {
                        UpdatePhase.downloading => '正在下载更新',
                        UpdatePhase.verifying => '正在校验安装包',
                        UpdatePhase.readyToInstall => '准备安装更新',
                        UpdatePhase.installPermissionNeeded => '需要安装权限',
                        UpdatePhase.installing => '请在系统界面确认',
                        UpdatePhase.error => '更新未完成',
                        _ => '发现新版本 ${release.versionName}',
                      },
                      style: context.text.heading,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '版本 ${release.versionName}（${release.versionCode}）· '
                      '${release.formattedSize} · ${release.abi}',
                      style: context.text.caption.copyWith(
                        color: colors.inkTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    0,
                    AppSpacing.xl,
                    AppSpacing.md,
                  ),
                  child: _body(context, ref, state, release),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.sm,
                  AppSpacing.xl,
                  AppSpacing.xl,
                ),
                child: _actions(context, ref, state, controller, release),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    UpdateState state,
    ReleaseManifest release,
  ) {
    final colors = context.colors;
    final runtimeNote = release.minVersionCode > state.currentVersionCode
        ? '此更新面向 ${release.minVersionCode} 及以上版本，当前版本较低，建议前往官网完整安装。'
        : null;
    switch (state.phase) {
      case UpdatePhase.downloading:
        final percent = (state.progress.clamp(0.0, 1.0) * 100).round();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.s),
              child: LinearProgressIndicator(
                value: state.progress > 0 ? state.progress : null,
                minHeight: 6,
                color: colors.accent,
                backgroundColor: colors.surfaceAlt,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '已下载 $percent% · ${_formatBytes(state.receivedBytes)} / '
              '${_formatBytes(state.totalBytes)}',
              style: context.text.caption.copyWith(color: colors.inkSecondary),
            ),
          ],
        );
      case UpdatePhase.verifying:
        return Row(
          children: <Widget>[
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                '正在校验安装包完整性、签名与设备架构…',
                style: context.text.bodySmall,
              ),
            ),
          ],
        );
      case UpdatePhase.readyToInstall:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '安装包已下载并通过校验。安装不会清除收藏、历史、登录状态与设置。',
              style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
            ),
            if (state.message != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                state.message!,
                style: context.text.caption.copyWith(color: colors.inkTertiary),
              ),
            ],
          ],
        );
      case UpdatePhase.installPermissionNeeded:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Android 需要你允许本应用安装其他应用，才能调起系统安装界面。应用不会绕过系统确认，也不会静默安装。',
              style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
            ),
          ],
        );
      case UpdatePhase.installing:
        return Text(
          '如果取消了系统安装，返回本应用后可再次尝试安装。',
          style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
        );
      case UpdatePhase.error:
        return Text(
          state.message ?? '更新未完成，请稍后重试。',
          style: context.text.bodySmall.copyWith(color: colors.danger),
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ReleaseNotesView(text: release.changelog),
            if (runtimeNote != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                runtimeNote,
                style: context.text.caption.copyWith(color: colors.warning),
              ),
            ],
            if (state.skipped) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                '已跳过此版本，你仍可手动安装。',
                style: context.text.caption.copyWith(color: colors.inkTertiary),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Text(
              '更新不会影响收藏、历史、登录状态与设置。',
              style: context.text.caption.copyWith(color: colors.inkTertiary),
            ),
          ],
        );
    }
  }

  Widget _actions(
    BuildContext context,
    WidgetRef ref,
    UpdateState state,
    UpdateController controller,
    ReleaseManifest release,
  ) {
    switch (state.phase) {
      case UpdatePhase.downloading:
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            TextButton(
              onPressed: controller.cancelDownload,
              child: const Text('取消下载'),
            ),
          ],
        );
      case UpdatePhase.verifying:
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            TextButton(
              onPressed: controller.cancelDownload,
              child: const Text('取消'),
            ),
          ],
        );
      case UpdatePhase.readyToInstall:
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            TextButton(
              onPressed: () => _close(context, ref),
              child: const Text('稍后'),
            ),
            const SizedBox(width: AppSpacing.sm),
            FilledButton(
              onPressed: controller.install,
              child: const Text('安装更新'),
            ),
          ],
        );
      case UpdatePhase.installPermissionNeeded:
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            TextButton(
              onPressed: () => _close(context, ref),
              child: const Text('稍后'),
            ),
            const SizedBox(width: AppSpacing.sm),
            FilledButton(
              onPressed: controller.openInstallPermissionSettings,
              child: const Text('前往开启'),
            ),
          ],
        );
      case UpdatePhase.installing:
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            TextButton(
              onPressed: () => _close(context, ref),
              child: const Text('关闭'),
            ),
            const SizedBox(width: AppSpacing.sm),
            FilledButton(
              onPressed: controller.install,
              child: const Text('再次安装'),
            ),
          ],
        );
      case UpdatePhase.error:
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            TextButton(
              onPressed: () => _close(context, ref),
              child: const Text('稍后'),
            ),
            const SizedBox(width: AppSpacing.sm),
            FilledButton(
              onPressed: state.apkPath == null && state.release != null
                  ? controller.retryDownload
                  : controller.install,
              child: const Text('重试'),
            ),
          ],
        );
      case UpdatePhase.checking:
        return const Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ],
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            FilledButton(
              onPressed: controller.download,
              child: const Text('立即下载'),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextButton(
                    onPressed: () async {
                      await controller.skipCurrentVersion();
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    child: const Text('跳过当前版本'),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: () => _close(context, ref),
                    child: const Text('稍后更新'),
                  ),
                ),
              ],
            ),
          ],
        );
    }
  }
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 MB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
