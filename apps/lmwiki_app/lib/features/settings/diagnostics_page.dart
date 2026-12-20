/// 诊断信息：只读展示本机真实计数，不上传，不展示正文与凭据。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/sync_status.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/settings_components.dart';
import '../community/official_session.dart';

class DiagnosticsPage extends ConsumerWidget {
  const DiagnosticsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncStatusProvider).value;
    final repository = ref.watch(repositoryProvider).value;
    final stats = repository?.stats() ?? const <String, Object?>{};
    final media = ref.watch(mediaLoaderProvider);
    final session = ref.watch(officialSessionProvider);

    return SettingsScaffold(
      title: '诊断信息',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.md,
              AppSpacing.page,
              0,
            ),
            child: SettingsStatusBanner(
              tone: SettingsStatusTone.info,
              title: '仅在本机查看',
              message:
                  '以下数字来自当前设备的真实运行状态，仅用于排查问题；不会自动上传，也不包含正文、账号凭据或 Cookie。',
            ),
          ),
          SettingsSection(
            title: '同步',
            children: <Widget>[
              _DiagRow(label: '上次同步', value: _time(status?.lastSyncedAt)),
              _DiagRow(
                label: '结果',
                value: status == null
                    ? '—'
                    : status.busy
                    ? '进行中'
                    : status.error == null
                    ? _outcomeLabel(status.report?.outcome)
                    : userMessageFor(status.error!),
              ),
              _DiagRow(label: '词条索引', value: '${status?.articles ?? 0} 条'),
              _DiagRow(label: '正文缓存', value: '${status?.documents ?? 0} 条'),
              _DiagRow(label: '收藏', value: '${status?.bookmarks ?? 0} 条'),
              if (status?.report != null) ...<Widget>[
                _DiagRow(
                  label: '本次变更',
                  value:
                      '${(status!.report!.inserted + status.report!.updated)} 条',
                ),
                _DiagRow(label: '本次失败', value: '${status.report!.failed} 条'),
              ],
            ],
          ),
          SettingsSection(
            title: '图片加载',
            footnote: '头像与正文图片分开计数；图片请求不计入词条预算，也不会读取账号或 Cookie。',
            children: <Widget>[
              _DiagRow(
                label: '正文图片',
                value:
                    '${media.imageRequestCount} 次请求 / ${media.imageFailureCount} 次失败',
              ),
              _DiagRow(
                label: '头像',
                value:
                    '${media.avatarRequestCount} 次请求 / ${media.avatarFailureCount} 次失败',
              ),
              _DiagRow(label: '重定向', value: '${media.redirectCount} 次'),
              _DiagRow(label: '网络失败', value: '${media.networkFailureCount} 次'),
              _DiagRow(label: '加载超时', value: '${media.timeoutFailureCount} 次'),
              _DiagRow(label: '策略拒绝', value: '${media.policyRejectionCount} 次'),
              _DiagRow(label: '解码失败', value: '${media.decodeFailureCount} 次'),
              _DiagRow(label: '内存缓存', value: '${media.cachedCount} 张'),
            ],
          ),
          SettingsSection(
            title: '官方网页会话',
            footnote:
                '只读取官方页面可见的登录区域与该账号公开的用户名/头像；不读取 Cookie、密码、验证码或表单内容。'
                '外部浏览器会话独立，App 无法读取时保持「无法确认」。',
            children: <Widget>[
              _DiagRow(label: '状态', value: session.status.label),
              _DiagRow(
                label: '当前身份',
                value: session.identity?.isUsable == true
                    ? session.identity!.name
                    : '未确认',
              ),
              _DiagRow(
                label: '证据来源',
                value: session.evidence.isEmpty ? '—' : session.evidence,
              ),
              _DiagRow(label: '最近检查', value: _time(session.checkedAt)),
            ],
          ),
          SettingsSection(
            title: '请求额度',
            footnote: '计数按实际发出的网络请求计算，重试同样计入；UTC 日期重置。关闭每日总量限制后仍继续计数，请求间隔、并发与 429 保护不变。',
            children: <Widget>[
              _DiagRow(
                label: '今日已用',
                value: status?.budgetLimit == 0
                    ? '${status?.budgetUsed ?? 0} 次（不限总量）'
                    : '${status?.budgetUsed ?? 0}/${status?.budgetLimit ?? 120}',
              ),
            ],
          ),
          SettingsSection(
            title: '本机数据',
            children: <Widget>[
              _DiagRow(label: '应用数据体积', value: _bytes(stats['cacheBytes'])),
              _DiagRow(label: '阅读历史', value: '${stats['history'] ?? 0} 条'),
            ],
          ),
        ],
      ),
    );
  }

  static String _time(DateTime? time) {
    if (time == null) return '尚未同步';
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$minute';
  }

  static String _outcomeLabel(SyncOutcome? outcome) => switch (outcome) {
    SyncOutcome.ok => '成功',
    SyncOutcome.partial => '部分成功',
    SyncOutcome.failed => '失败',
    SyncOutcome.skipped => '已跳过',
    null => '—',
  };

  static String _bytes(Object? raw) {
    final value = raw is int ? raw : 0;
    if (value < 1024) return '$value B';
    if (value < 1024 * 1024) return '${(value / 1024).toStringAsFixed(1)} KB';
    return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _DiagRow extends StatelessWidget {
  const _DiagRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 46),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              flex: 2,
              child: Text(
                label,
                style: context.text.bodySmall.copyWith(
                  fontSize: 14,
                  height: 1.4,
                  color: colors.inkSecondary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              flex: 3,
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: context.text.bodySmall.copyWith(
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                  color: colors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
