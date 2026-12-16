/// 测试基础设施：临时目录 + 预置索引 + 不联网的传输层。
library;

import 'dart:io';

import 'package:lmwiki_app/bootstrap/app_environment.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

/// 抛出「网络不可用」的传输层，用于验证降级与离线提示。
class FailingTransport implements HttpTransport {
  @override
  Future<HttpResponseData> send(
    HttpRequestSpec spec, {
    CancelToken? cancelToken,
  }) async {
    throw const NetworkUnavailableError(message: 'offline');
  }

  @override
  void close() {}
}

/// 构造一个独立的测试环境（每个测试一个临时目录）。
///
/// 全部使用同步文件 API：`testWidgets` 运行在伪异步环境里，
/// `await` 真实文件 I/O 不会完成，会直接把测试挂住。
AppEnvironment createTestEnvironment({
  List<ArticleIndexEntry> index = const <ArticleIndexEntry>[],
  List<ArticleDocument> documents = const <ArticleDocument>[],
  bool offline = true,
  bool enableHomeModules = false,
  Uri? analyticsUrl,
  HttpTransport Function()? transportFactory,
}) {
  final directory = Directory.systemTemp.createTempSync('lmwiki_app_test');
  final environment = AppEnvironment(
    dataDirectory: directory,
    analyticsUrl: analyticsUrl,
    enableHomeModules: enableHomeModules,
    transportFactory:
        transportFactory ?? (offline ? FailingTransport.new : null),
  );
  if (index.isNotEmpty || documents.isNotEmpty) {
    final database = LmWikiDatabase.open(environment.databasePath);
    if (index.isNotEmpty) {
      database.replaceIndexSnapshot(index, snapshotAt: _snapshotAt);
    }
    for (final document in documents) {
      database.saveDocument(document, tier: ContentTier.normal);
    }
    database.close();
  }
  return environment;
}

final DateTime _snapshotAt = DateTime.utc(2026, 12, 11);

/// 一条正常的索引记录。
ArticleIndexEntry sampleEntry({
  required String slug,
  required String title,
  List<String> tags = const <String>['原创'],
  int? pageId,
  ContentTier tier = ContentTier.normal,
  MediaStatus status = MediaStatus.found,
  MediaType type = MediaType.game,
}) {
  return ArticleIndexEntry(
    slug: slug.startsWith('/') ? slug : '/$slug',
    title: title,
    tags: tags,
    pageId: pageId,
    tier: tier,
    primaryStatus: status,
    mediaType: type,
    indexedAt: _snapshotAt,
    lastSeenInIndex: _snapshotAt,
  );
}

/// 一份可缓存的正文文档。
ArticleDocument sampleDocument({
  required String slug,
  required String title,
  List<ContentBlock>? blocks,
  List<String> tags = const <String>['原创'],
  String? discussionUrl,
  int? discussionCount,
}) {
  final normalized = slug.startsWith('/') ? slug : '/$slug';
  return ArticleDocument(
    slug: normalized,
    url: 'https://lostmedia.wikidot.com$normalized',
    title: title,
    tags: tags,
    blocks:
        blocks ??
        <ContentBlock>[
          HeadingBlock(
            level: 2,
            inlines: <InlineContent>[TextInline(text: '背景')],
          ),
          ParagraphBlock(
            inlines: <InlineContent>[
              const TextInline(text: '这是一段真实的正文，用于验证原生渲染。'),
            ],
          ),
          ListBlock(
            ordered: false,
            items: <ListItem>[
              ListItem(inlines: <InlineContent>[TextInline(text: '第一条')]),
              ListItem(inlines: <InlineContent>[TextInline(text: '第二条')]),
            ],
          ),
          UnsupportedBlock(
            element: 'div',
            classes: const <String>['custom-widget'],
            text: '未支持区块的可见文本',
            htmlExcerpt: '<div class="custom-widget">…</div>',
          ),
        ],
    metadata: ArticleMetadata(
      createdAt: DateTime.utc(2026, 11, 29),
      createdBy: 'BillWGong',
      lastEditedAt: DateTime.utc(2026, 12, 6),
      lastEditedBy: 'BillWGong',
    ).copyWith(discussionUrl: discussionUrl, discussionCount: discussionCount),
    // 示例缓存视为刚刚抓取：避免 widget 测试意外触发在线验证。
    fetchedAt: DateTime.now().toUtc(),
    contentHash: 'hash-$slug',
  );
}
