/// 官方协作容器的真实 Widget 生命周期。
///
/// 覆盖 initState 阶段读取主题导致的红屏，以及主题切换时不重建控制器。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/design_system/app_colors.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/community/official_web_page.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import '../support/fake_webview_platform.dart';

void main() {
  late FakeWebViewPlatform platform;

  setUp(() {
    platform = FakeWebViewPlatform();
    WebViewPlatform.instance = platform;
  });

  testWidgets('打开官方页面不读取 initState 主题，切换主题复用控制器', (WidgetTester tester) async {
    final mode = ValueNotifier<ThemeMode>(ThemeMode.light);
    addTearDown(mode.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: ValueListenableBuilder<ThemeMode>(
          valueListenable: mode,
          builder: (BuildContext context, ThemeMode value, Widget? child) {
            return MaterialApp(
              theme: AppTheme.light(serifBody: true),
              darkTheme: AppTheme.dark(serifBody: true),
              themeMode: value,
              themeAnimationDuration: Duration.zero,
              home: OfficialWebPage(
                url: Uri.parse('https://lostmedia.wikidot.com/'),
                title: '官方页面',
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byKey(FakeWebViewWidget.widgetKey), findsOneWidget);
    expect(platform.controllerCreations, 1);
    final controller = platform.lastController!;
    expect(
      controller.loadedRequest?.uri.toString(),
      'https://lostmedia.wikidot.com/',
    );
    expect(controller.javaScriptMode, JavaScriptMode.unrestricted);
    expect(controller.backgroundColor, AppColors.light.paper);
    expect(controller.navigationDelegate, isA<FakeNavigationDelegate>());

    mode.value = ThemeMode.dark;
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(platform.controllerCreations, 1);
    expect(controller.backgroundColor, AppColors.dark.paper);
    expect(find.byKey(FakeWebViewWidget.widgetKey), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('官方页面加载失败只标记主框架错误，不隐藏页面状态', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(serifBody: true),
          home: OfficialWebPage(
            url: Uri.parse('https://www.wikidot.com/account'),
            title: '官方账号',
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    final delegate =
        platform.lastController!.navigationDelegate! as FakeNavigationDelegate;
    delegate.onProgress!(40);
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    delegate.onPageFinished!('https://www.wikidot.com/account');
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    // 无法从页面取得可靠证据时保持「暂时无法确认」，不冒充已登录。
    expect(find.text('暂时无法确认会话'), findsOneWidget);
  });
}
