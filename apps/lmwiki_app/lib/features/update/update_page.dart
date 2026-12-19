/// 设置 → 检查更新：手动检查、更新日志、下载进度与安装状态（ADR 0033）。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_info.dart';
import '../../bootstrap/app_providers.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_detail_scaffold.dart';
import 'update_controller.dart';
import 'update_models.dart';
import 'update_ui.dart';

class UpdatePage extends ConsumerStatefulWidget {
  const UpdatePage({super.key});

  @override
  ConsumerState<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends ConsumerState<UpdatePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(updateControllerProvider);
      if (state.phase == UpdatePhase.idle &&
          ref.read(appEnvironmentProvider).backendUrl != null) {
        unawaited(ref.read(updateControllerProvider.notifier).checkManually());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(updateControllerProvider);
    final controller = ref.read(updateControllerProvider.notifier);
    final colors = context.colors;
    final configured = ref.watch(appEnvironmentProvider).backendUrl != null;
    return AppDetailScaffold(
      title: '检查更新',
      fallbackLocation: '/me',
      child: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.lg,
        ),
        children: <Widget>[
          Text('当前版本', style: context.text.subheading),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${AppInfo.version}（${AppInfo.versionCode}）· ${AppInfo.buildLabel}',
            style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.lg),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: state.isBusy || !configured
                  ? null
                  : controller.checkManually,
              icon: state.phase == UpdatePhase.checking
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh, size: 18),
              label: const Text('检查更新'),
            ),
          ),
          if (!configured) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              '当前版本未配置更新服务，可前往官网查看新版本。',
              style: context.text.caption.copyWith(color: colors.inkTertiary),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          _status(context, ref, state, controller),
          const SizedBox(height: AppSpacing.xxl),
          Text('关于更新', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '更新检查只发送当前版本号与设备架构，不携带安装标识，也不依赖统计授权。',
            style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '下载完成后会校验安装包完整性、签名与设备架构，再交给 Android 系统安装界面；'
            '不会静默安装，也不会影响收藏、历史、草稿、登录状态与设置。',
            style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.huge),
        ],
      ),
    );
  }

  Widget _status(
    BuildContext context,
    WidgetRef ref,
    UpdateState state,
    UpdateController controller,
  ) {
    final colors = context.colors;
    String? message;
    Widget? releaseCard;
    final release = state.release;

    switch (state.phase) {
      case UpdatePhase.idle:
        return const SizedBox.shrink();
      case UpdatePhase.checking:
        message = '正在检查更新…';
      case UpdatePhase.upToDate:
        message = state.message ?? '已是最新版本。';
        if (release != null) {
          message =
              '${message!} 当前发布版本 ${release.versionName}（${release.versionCode}）。';
        }
      case UpdatePhase.error:
        if (release == null) {
          return _ErrorCard(
            message: state.message ?? '暂时无法检查更新，请稍后重试。',
            onRetry: controller.checkManually,
          );
        }
      default:
        break;
    }

    if (release != null && state.phase != UpdatePhase.upToDate) {
      releaseCard = _ReleaseCard(state: state, release: release);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (message != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(AppRadius.l),
              border: Border.all(color: colors.line),
            ),
            child: Row(
              children: <Widget>[
                if (state.phase == UpdatePhase.checking) ...<Widget>[
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
                if (state.phase == UpdatePhase.upToDate) ...<Widget>[
                  Icon(Icons.check_circle_outline, size: 18, color: colors.success),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Expanded(
                  child: Text(
                    message,
                    style: context.text.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        if (releaseCard != null) releaseCard,
        if (state.phase == UpdatePhase.downloading) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          _progress(context, state),
        ],
        if (state.phase == UpdatePhase.verifying) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text('正在校验安装包…', style: context.text.bodySmall),
            ],
          ),
        ],
        if (state.phase == UpdatePhase.error && state.message != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Text(
            state.message!,
            style: context.text.bodySmall.copyWith(color: colors.danger),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        _actions(context, ref, state, controller, release),
      ],
    );
  }

  Widget _progress(BuildContext context, UpdateState state) {
    final colors = context.colors;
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
        const SizedBox(height: AppSpacing.xs),
        Text(
          '已下载 $percent% · ${(state.receivedBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
          ' / ${(state.totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB',
          style: context.text.caption.copyWith(color: colors.inkTertiary),
        ),
      ],
    );
  }

  Widget _actions(
    BuildContext context,
    WidgetRef ref,
    UpdateState state,
    UpdateController controller,
    ReleaseManifest? release,
  ) {
    switch (state.phase) {
      case UpdatePhase.available:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (state.message != null) ...<Widget>[
              Text(
                state.message!,
                style: context.text.caption.copyWith(
                  color: context.colors.inkTertiary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            FilledButton(
              onPressed: controller.download,
              child: const Text('立即下载'),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: <Widget>[
                if (state.skipped)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: controller.restoreSkippedVersion,
                      child: const Text('恢复此版本提示'),
                    ),
                  )
                else
                  Expanded(
                    child: OutlinedButton(
                      onPressed: controller.skipCurrentVersion,
                      child: const Text('跳过当前版本'),
                    ),
                  ),
              ],
            ),
          ],
        );
      case UpdatePhase.downloading:
      case UpdatePhase.verifying:
        return Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: controller.cancelDownload,
            child: const Text('取消下载'),
          ),
        );
      case UpdatePhase.readyToInstall:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (state.message != null) ...<Widget>[
              Text(
                state.message!,
                style: context.text.caption.copyWith(
                  color: context.colors.inkTertiary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            FilledButton(
              onPressed: controller.install,
              child: const Text('安装更新'),
            ),
          ],
        );
      case UpdatePhase.installPermissionNeeded:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Android 需要你允许本应用安装其他应用，才能调起系统安装界面。应用不会绕过系统确认，也不会静默安装。',
              style: context.text.bodySmall.copyWith(
                color: context.colors.inkSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton(
              onPressed: controller.openInstallPermissionSettings,
              child: const Text('前往开启'),
            ),
          ],
        );
      case UpdatePhase.installing:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              '如果取消了系统安装，返回本应用后可再次尝试安装。',
              style: context.text.bodySmall.copyWith(
                color: context.colors.inkSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton(
              onPressed: controller.install,
              child: const Text('再次安装'),
            ),
          ],
        );
      case UpdatePhase.error:
        return Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: release == null
                ? controller.checkManually
                : (state.apkPath == null
                    ? controller.retryDownload
                    : controller.install),
            child: const Text('重试'),
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(AppRadius.l),
            border: Border.all(color: colors.line),
          ),
          child: Text(
            message,
            style: context.text.bodySmall.copyWith(color: colors.danger),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: onRetry,
            child: const Text('重试'),
          ),
        ),
      ],
    );
  }
}

class _ReleaseCard extends StatelessWidget {
  const _ReleaseCard({required this.state, required this.release});

  final UpdateState state;
  final ReleaseManifest release;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final localDate = release.publishedAt.toLocal();
    final date =
        '${localDate.year}-${localDate.month.toString().padLeft(2, '0')}-${localDate.day.toString().padLeft(2, '0')}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.l),
        border: Border.all(color: colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '新版本 ${release.versionName}（${release.versionCode}）',
            style: context.text.subheading,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${release.formattedSize} · ${release.abi} · 发布于 $date',
            style: context.text.caption.copyWith(color: colors.inkTertiary),
          ),
          const SizedBox(height: AppSpacing.md),
          ReleaseNotesView(text: release.changelog),
          if (release.minVersionCode > state.currentVersionCode) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              '此更新面向 ${release.minVersionCode} 及以上版本，当前版本较低，建议前往官网完整安装。',
              style: context.text.caption.copyWith(color: colors.warning),
            ),
          ],
        ],
      ),
    );
  }
}
