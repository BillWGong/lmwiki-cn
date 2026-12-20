/// 设置 → 检查更新：手动检查、更新日志、下载进度与安装状态（ADR 0033）。
///
/// 面向普通用户展示版本、更新说明与操作；版本码、架构等内部字段不在此页暴露。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_info.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/archive_mark.dart';
import '../../design_system/components/settings_components.dart';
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
    return SettingsScaffold(
      title: '检查更新',
      fallbackLocation: '/me',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.lg,
              AppSpacing.page,
              0,
            ),
            child: Row(
              children: <Widget>[
                const ArchiveMark(size: 42),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        AppInfo.name,
                        style: context.text.heading.copyWith(
                          fontSize: 20,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        '当前版本 ${AppInfo.version}',
                        style: context.text.bodySmall.copyWith(
                          fontSize: 14,
                          color: colors.inkSecondary,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.lg,
              AppSpacing.page,
              0,
            ),
            child: SizedBox(
              width: double.infinity,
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
          ),
          if (!configured)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.md,
                AppSpacing.page,
                0,
              ),
              child: SettingsStatusBanner(
                tone: SettingsStatusTone.warning,
                title: '更新服务未配置',
                message: '当前版本未配置更新服务，可前往官网查看新版本。',
                actionLabel: '访问官网',
                onAction: () => openExternalLink(
                  context,
                  Uri.parse(AppInfo.projectHomepageUrl),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.xl,
              AppSpacing.page,
              0,
            ),
            child: _status(context, ref, state, controller),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.xxl,
              AppSpacing.page,
              0,
            ),
            child: SettingsStatusBanner(
              tone: SettingsStatusTone.info,
              title: '关于更新',
              message:
                  '更新检查不携带安装标识，也不依赖统计授权。\n'
                  '不会静默安装，也不会影响收藏、历史、草稿、登录状态与设置。',
            ),
          ),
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
    String? message;
    Widget? releaseCard;
    final release = state.release;

    switch (state.phase) {
      case UpdatePhase.idle:
        return const SizedBox.shrink();
      case UpdatePhase.checking:
        return SettingsStatusBanner(
          tone: SettingsStatusTone.info,
          leading: const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          message: '正在检查更新…',
        );
      case UpdatePhase.upToDate:
        message = state.message ?? '已是最新版本。';
        if (release != null) {
          message = '$message 当前发布版本 ${release.versionName}。';
        }
      case UpdatePhase.error:
        if (release == null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SettingsStatusBanner(
                tone: SettingsStatusTone.error,
                title: '暂时无法检查更新',
                message: state.message ?? '暂时无法检查更新，请稍后重试。',
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: controller.checkManually,
                child: const Text('重试'),
              ),
            ],
          );
        }
      default:
        break;
    }

    if (release != null && state.phase != UpdatePhase.upToDate) {
      releaseCard = _ReleaseCard(state: state, release: release);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (state.phase == UpdatePhase.upToDate)
          SettingsStatusBanner(
            tone: SettingsStatusTone.success,
            message: message ?? '已是最新版本。',
          ),
        if (state.phase == UpdatePhase.error && state.message != null) ...<Widget>[
          SettingsStatusBanner(
            tone: SettingsStatusTone.error,
            message: state.message!,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        ?releaseCard,
        if (state.phase == UpdatePhase.downloading) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          _progress(context, state),
        ],
        if (state.phase == UpdatePhase.verifying) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          const SettingsStatusBanner(
            tone: SettingsStatusTone.info,
            leading: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            message: '正在校验安装包…',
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
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.borderL,
        border: Border.all(color: colors.line),
      ),
      child: Column(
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
            '已下载 $percent% · ${(state.receivedBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
            ' / ${(state.totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB',
            style: context.text.caption.copyWith(
              fontSize: 13,
              color: colors.inkSecondary,
            ),
          ),
        ],
      ),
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
                  fontSize: 13,
                  color: context.colors.inkSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            FilledButton(
              onPressed: controller.download,
              child: const Text('立即下载'),
            ),
            const SizedBox(height: AppSpacing.xs),
            OutlinedButton(
              onPressed: state.skipped
                  ? controller.restoreSkippedVersion
                  : controller.skipCurrentVersion,
              child: Text(state.skipped ? '恢复此版本提示' : '跳过当前版本'),
            ),
          ],
        );
      case UpdatePhase.downloading:
      case UpdatePhase.verifying:
        return OutlinedButton(
          onPressed: controller.cancelDownload,
          child: const Text('取消下载'),
        );
      case UpdatePhase.readyToInstall:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const SettingsStatusBanner(
              tone: SettingsStatusTone.success,
              title: '安装包已准备好',
              message: '安装不会清除收藏、历史、登录状态与设置，完成后由系统安装界面确认。',
            ),
            if (state.message != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                state.message!,
                style: context.text.caption.copyWith(
                  fontSize: 13,
                  color: context.colors.inkSecondary,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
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
            const SettingsStatusBanner(
              tone: SettingsStatusTone.warning,
              title: '需要允许安装应用',
              message:
                  'Android 需要你允许本应用安装其他应用，才能调起系统安装界面。应用不会绕过系统确认，也不会静默安装。',
            ),
            const SizedBox(height: AppSpacing.md),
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
            const SizedBox(height: AppSpacing.md),
            OutlinedButton(
              onPressed: controller.install,
              child: const Text('再次安装'),
            ),
          ],
        );
      case UpdatePhase.error:
        return FilledButton(
          onPressed: release == null
              ? controller.checkManually
              : (state.apkPath == null
                  ? controller.retryDownload
                  : controller.install),
          child: const Text('重试'),
        );
      default:
        return const SizedBox.shrink();
    }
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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '新版本 ${release.versionName}',
                  style: context.text.subheading.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colors.accentSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  release.channel == 'stable' ? '正式版' : '测试版',
                  style: context.text.caption.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '约 ${release.formattedSize} · 发布于 $date',
            style: context.text.caption.copyWith(
              fontSize: 13,
              color: colors.inkSecondary,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Divider(height: 1, color: colors.line),
          ),
          ReleaseNotesView(text: release.changelog),
          if (release.minVersionCode > state.currentVersionCode) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              '此更新面向较新的版本，当前版本较低，建议前往官网完整安装。',
              style: context.text.caption.copyWith(
                fontSize: 13,
                color: colors.warning,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
