/// 离线判定：请求失败后全局网络状态必须变为离线。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/features/article/article_controller.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/test_env.dart';

void main() {
  test('未缓存词条请求失败后标记离线', () async {
    final environment = createTestEnvironment(
      index: <ArticleIndexEntry>[sampleEntry(slug: '/kang', title: 'KANG虚拟机')],
    );
    final container = ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
      ],
    );
    addTearDown(container.dispose);
    await container.read(repositoryProvider.future);

    // 保持订阅，避免 autoDispose 在等待期间销毁 provider。
    final subscription = container.listen(articleProvider('/kang'), (_, _) {});
    addTearDown(subscription.close);
    final view = await container.read(articleProvider('/kang').future);
    expect(view, isA<MissingArticleView>());
    expect((view as MissingArticleView).degraded, isTrue);
    expect(container.read(networkStatusProvider), isTrue);
  });
}
