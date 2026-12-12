/// 设计系统黄金测试：明暗两套主题下的通用组件。
///
/// 只覆盖不依赖动画与真实数据的组件，避免黄金文件抖动。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/design_system/app_colors.dart';
import 'package:lmwiki_app/design_system/app_spacing.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/design_system/components/article_row.dart';
import 'package:lmwiki_app/design_system/components/badges.dart';
import 'package:lmwiki_app/design_system/components/foundation.dart';
import 'package:lmwiki_app/design_system/components/states.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

Future<void> _pumpGallery(WidgetTester tester, ThemeData theme) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Builder(
        builder: (BuildContext context) {
          final colors = context.colors;
          return Scaffold(
            body: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      AppSpacing.lg,
                      AppSpacing.page,
                      AppSpacing.sm,
                    ),
                    child: SectionHeader(title: '搜索结果'),
                  ),
                  ArticleRow(
                    title: 'KANG虚拟机',
                    status: MediaStatus.partiallyFound,
                    mediaType: MediaType.app,
                    tags: const <String>['原创', '需更新'],
                    snippet: '一款 1998 年发布的 Windows 共享软件，安装包仍可在旧光盘中找到。',
                    onTap: () {},
                  ),
                  ArticleRow(
                    title: '多维爱眼体操',
                    status: MediaStatus.lost,
                    mediaType: MediaType.video,
                    tags: const <String>['原创', '缺少来源'],
                    trailing: const TagBadge(label: '正文匹配'),
                    onTap: () {},
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.page,
                      vertical: AppSpacing.md,
                    ),
                    child: Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: <Widget>[
                        const TagBadge(label: '原创'),
                        const TagBadge(label: '图像'),
                        TagBadge(
                          label: '游戏',
                          color: colors.accent,
                          onTap: () {},
                        ),
                      ],
                    ),
                  ),
                  const OfflineBanner(),
                  const SizedBox(
                    height: 220,
                    child: EmptyState(
                      icon: Icons.search_off,
                      title: '没有匹配的词条',
                      hint: '试试标题里的两个字，或换成站内使用的标签。',
                    ),
                  ),
                  ErrorInline(
                    error: const NetworkUnavailableError(message: 'offline'),
                    onRetry: () {},
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      0,
                      AppSpacing.page,
                      AppSpacing.xxl,
                    ),
                    child: MetaLine(parts: <String>['索引更新于 12 月 11 日 21:40']),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('通用组件（浅色）', (WidgetTester tester) async {
    await _pumpGallery(tester, AppTheme.light());
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/gallery_light.png'),
    );
  });

  testWidgets('通用组件（深色）', (WidgetTester tester) async {
    await _pumpGallery(tester, AppTheme.dark());
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/gallery_dark.png'),
    );
  });
}
