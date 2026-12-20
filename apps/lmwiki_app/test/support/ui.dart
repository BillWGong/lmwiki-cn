/// Widget 测试共用的界面操作辅助。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/design_system/components/bottom_nav.dart';

/// 切换底部导航。
///
/// 首页统计行也会出现「收藏」等文字，所以必须限定在导航栏内查找；
/// 切换后再补两帧，等待异步 provider 从 loading 落到 data。
Future<void> tapNav(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(AppBottomNav), matching: find.text(label)),
  );
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 120));
  await tester.pump(const Duration(milliseconds: 120));
}

/// 「我的」只保留账号、阅读档案与个人入口，设置通过列表中的「设置」进入。
Future<void> openSettings(WidgetTester tester) async {
  await tapNav(tester, '我的');
  await tester.tap(find.text('设置'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}
