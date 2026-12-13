/// 全站通告：原生阅读站内公开页面 `notice:NN`。
///
/// 通告不在 `/all:all` 索引中，不能按普通词条打开；
/// 这里直接读取官方页面并应用同一套内容政策与渲染器。
/// 读取失败或页面结构异常时提供官方网页入口，不伪造成功。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_detail_scaffold.dart';
import '../../design_system/components/states.dart';
import '../article/article_renderer.dart';
import '../article/media/media_loader.dart';
import 'official_web_entry.dart';
import 'site_link.dart';

final noticeProvider = FutureProvider.autoDispose.family<ArticleView, String>(
  (Ref ref, String slug) async {
    final repository = await ref.watch(repositoryProvider.future);
    return repository.fetchPage(slug);
  },
  name: 'notice',
  retry: (int retryCount, Object error) => null,
);

class NoticePage extends ConsumerWidget {
  const NoticePage({super.key, required this.slug});

  /// 例如 `/notice:56`。
  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notice = ref.watch(noticeProvider(slug));
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final media = ref.watch(mediaLoaderProvider);
    final fontFamily = settings.readingFont == ReadingFont.serif
        ? ReadingFontFamily.serif
        : ReadingFontFamily.sans;
    final source = Uri.parse('https://lostmedia.wikidot.com$slug');

    return AppDetailScaffold(
      title: '全站通告',
      actions: <Widget>[
        IconButton(
          tooltip: '在官方网页打开',
          icon: const Icon(Icons.open_in_new, size: 20),
          onPressed: () => openOfficialWeb(context, source, title: '全站通告'),
        ),
      ],
      child: notice.when(
        loading: () => const SkeletonRows(rows: 3),
        error: (Object error, StackTrace stackTrace) => ErrorInline(
          error: error,
          onRetry: () => ref.invalidate(noticeProvider(slug)),
        ),
        data: (ArticleView view) => switch (view) {
          FullArticleView() => _NoticeBody(
            view: view,
            settings: settings,
            fontFamily: fontFamily,
            media: media,
          ),
          RestrictedArticleView() => EmptyState(
            icon: Icons.shield_outlined,
            title: '这条通告含内容警告',
            hint: '应用内不展示正文，可前往官方页面阅读。',
            actionLabel: '打开原文',
            onAction: () => openExternalLink(context, source),
          ),
          MissingArticleView() => EmptyState(
            icon: Icons.cloud_off,
            title: '暂时无法读取这条通告',
            hint: _codeHint(view.errorCode),
            actionLabel: '重试',
            onAction: () => ref.invalidate(noticeProvider(slug)),
            secondaryActionLabel: '打开原文',
            onSecondaryAction: () => openExternalLink(context, source),
          ),
        },
      ),
    );
  }

  static String? _codeHint(String? code) => switch (code) {
    'network_unavailable' => '当前没有网络连接，稍后再试。',
    'timeout' => '连接超时，可能是网络较慢。',
    'connection_failed' => '无法连接到站点，请稍后再试。',
    'budget_exhausted' => '今日请求已达上限，可前往设置调整。',
    'parse_failure' => '这条通告暂时无法解析，可前往官方页面阅读。',
    final String value when value.startsWith('http_5') => '站点暂时不可用，请稍后再试。',
    _ => null,
  };
}

class _NoticeBody extends StatelessWidget {
  const _NoticeBody({
    required this.view,
    required this.settings,
    required this.fontFamily,
    required this.media,
  });

  final FullArticleView view;
  final AppSettings settings;
  final ReadingFontFamily fontFamily;
  final MediaLoader media;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.huge),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            14,
            AppSpacing.page,
            AppSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                view.title,
                style: context.text.title.copyWith(
                  fontSize: 24,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              if (view.metadata.createdAt != null)
                Text(
                  _formatTime(view.metadata.createdAt!),
                  style: context.text.micro.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
          child: ArticleBody(
            blocks: view.blocks,
            fontFamily: fontFamily,
            scale: settings.readingScale.factor,
            lineHeight: settings.readingLineHeight.factor,
            media: media,
            topPadding: AppSpacing.md,
            onInternalLink: (String target) => openSitePath(context, target),
            onExternalLink: (Uri uri) => openExternalLink(context, uri),
            onUserTap: (UserInline user) => openSitePath(
              context,
              user.profileUrl ?? '',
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
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  openExternalLink(context, Uri.parse(view.sourceUrl)),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('查看原文与评论'),
            ),
          ),
        ),
      ],
    );
  }

  static String _formatTime(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$minute';
  }
}
