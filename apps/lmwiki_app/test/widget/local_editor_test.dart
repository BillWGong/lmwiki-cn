/// 本地编辑器：编辑、保存、预览、差异（Phase 5.1）。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/editor/local_editor_page.dart';
import 'package:lmwiki_app/features/editor/local_draft_store.dart';

import '../support/test_env.dart';

void main() {
  testWidgets('输入源码后可保存、预览与查看差异', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final environment = createTestEnvironment();
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appEnvironmentProvider.overrideWithValue(environment),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const LocalEditorPage(slug: '/demo', title: '演示词条'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '+ 标题\n\n**粗体** 与 //斜体//');
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byTooltip('保存草稿'));
    await tester.pumpAndSettle();

    final store = LocalDraftStore(
      File('${environment.dataDirectory.path}/edit_drafts.json'),
    );
    final saved = store.load('/demo');
    expect(saved, isNotNull);
    expect(saved!.source, contains('+ 标题'));
    expect(saved.title, '演示词条');

    await tester.tap(find.text('预览'));
    await tester.pumpAndSettle();
    expect(find.textContaining('本地预览'), findsOneWidget);
    expect(find.text('标题'), findsOneWidget);

    await tester.tap(find.text('差异'));
    await tester.pumpAndSettle();
    expect(find.textContaining('行级差异'), findsOneWidget);
    expect(find.textContaining('+ 标题'), findsWidgets);
  });
}
