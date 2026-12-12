/// 动效 Token 与页面转场。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_app/design_system/app_motion.dart';
import 'package:lmwiki_app/navigation/transitions.dart';

void main() {
  test('三档时长落在约定区间', () {
    expect(AppMotion.fast.inMilliseconds, inInclusiveRange(100, 150));
    expect(AppMotion.normal.inMilliseconds, inInclusiveRange(180, 250));
    expect(AppMotion.page.inMilliseconds, inInclusiveRange(250, 320));
  });

  test('词条转场使用页面档时长', () {
    final page = AppTransitions.article(
      key: const ValueKey<String>('a'),
      child: const SizedBox.shrink(),
    );
    expect(page, isA<CustomTransitionPage<void>>());
    expect(page.transitionDuration, AppMotion.page);
    expect(page.reverseTransitionDuration, AppMotion.normal);
  });

  testWidgets('系统减少动画时动效时长为零', (WidgetTester tester) async {
    Duration? resolved;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Builder(
          builder: (BuildContext context) {
            resolved = AppMotion.resolve(context, AppMotion.page);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(resolved, Duration.zero);
  });

  testWidgets('默认设置下动效时长保持原值', (WidgetTester tester) async {
    Duration? resolved;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(),
        child: Builder(
          builder: (BuildContext context) {
            resolved = AppMotion.resolve(context, AppMotion.normal);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(resolved, AppMotion.normal);
  });
}
