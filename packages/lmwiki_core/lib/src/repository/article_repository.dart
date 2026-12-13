/// 面向 UI 的仓库接口。
///
/// UI 只依赖本文件暴露的类型：不接触 SQLite、原始 HTML、网络解析细节。
library;

import 'dart:convert';

import '../database/lmwiki_database.dart';
import '../models/content_block.dart';
import '../models/entities.dart';
import '../models/enums.dart';
import '../models/errors.dart';
import '../network/clock.dart';
import '../network/http_transport.dart';
import '../network/request_budget.dart';
import '../network/request_scheduler.dart';
import '../search/search_service.dart';
import '../sync/sync_coordinator.dart';
import '../upstream/forum_feed_adapter.dart';
import '../upstream/home_adapter.dart';
import '../upstream/home_snapshot_codec.dart';

/// 词条视图。
sealed class ArticleView {
  const ArticleView(
      {required this.slug, required this.title, required this.tags});

  final String slug;
  final String title;
  final List<String> tags;
}

/// 可展示的完整词条。
final class FullArticleView extends ArticleView {
  const FullArticleView({
    required super.slug,
    required super.title,
    required super.tags,
    required this.articleId,
    required this.blocks,
    required this.cached,
    required this.fetchedAt,
    required this.sourceUrl,
    required this.metadata,
    this.license = 'CC BY-SA 4.0',
    this.notice,
    this.stale = false,
    this.errorCode,
    this.discussionUrl,
    this.discussionCount,
    this.contentHash = '',
    this.needsRefresh = false,
  });

  final int articleId;
  final List<ContentBlock> blocks;

  /// true 表示离线缓存命中（可能不是最新）。
  final bool cached;
  final DateTime fetchedAt;
  final String sourceUrl;

  /// 创建者 / 最后编辑者等署名信息（AR-3）。
  final ArticleMetadata metadata;
  final String license;
  final String? notice;

  /// true 表示在线刷新失败后回退到旧缓存，界面应提示内容可能不是最新。
  final bool stale;

  /// 回退时的稳定错误码（如 `network_unavailable`、`timeout`、`http_503`）。
  final String? errorCode;

  /// 词条关联讨论串（来自页面 `#discuss-button`）；没有则为空。
  final String? discussionUrl;
  final int? discussionCount;

  /// 正文内容哈希：用于判断静默刷新后正文是否真的变化。
  final String contentHash;

  /// 缓存可用但已知可能过期（首页最近编辑、sitemap 水位或 TTL）。
  final bool needsRefresh;
}

/// 受限词条：只有标题、标签、原因与站外链接，**没有 blocks**。
final class RestrictedArticleView extends ArticleView {
  const RestrictedArticleView({
    required super.slug,
    required super.title,
    required super.tags,
    required this.reasons,
    required this.sourceUrl,
  });

  final List<String> reasons;
  final String sourceUrl;
}

/// 不存在 / 未索引 / 同步降级。
final class MissingArticleView extends ArticleView {
  const MissingArticleView({
    required super.slug,
    super.title = '',
    super.tags = const <String>[],
    required this.message,
    this.degraded = false,
    this.errorCode,
  });

  final String message;
  final bool degraded;

  /// 降级原因：`network_unavailable`、`timeout`、`connection_failed`、
  /// `http_5xx`、`budget_exhausted` 等。UI 据此给出不同提示，不显示原始错误码。
  final String? errorCode;
}

/// 收藏视图。
final class BookmarkView {
  const BookmarkView({required this.bookmark, this.entry});

  final Bookmark bookmark;
  final ArticleIndexEntry? entry;
}

/// 阅读历史视图。
final class HistoryView {
  const HistoryView({required this.entry, this.index});

  final ReadingHistoryEntry entry;
  final ArticleIndexEntry? index;
}

/// 仓库接口。
abstract interface class LmWikiRepository {
  Future<SearchResults> search(SearchQuery query);

  Future<ArticleView> openArticle(String slug, {bool offline = false});

  /// 验证已缓存词条是否更新；[force] 用于下拉刷新与编辑后返回。
  ///
  /// 失败时保留旧缓存并在 [FullArticleView.errorCode] 中给出原因。
  Future<ArticleView> revalidateArticle(
    String slug, {
    bool force = false,
    bool offline = false,
  });

  /// 读取不在索引中的公开站内页面（全站通告等），不落库。
  Future<ArticleView> fetchPage(String slug);

  /// 深链接校正：`pageId` 优先于 `slug`（词条被重命名时以 pageId 为准）。
  ///
  /// 返回索引中的规范 slug（含前导 `/`）；都不存在时返回 null。
  String? canonicalSlug({required String slug, int? pageId});

  List<BookmarkView> listBookmarks();

  /// 返回切换后的状态（true = 已收藏）。
  bool toggleBookmark(String slug, {String? note});

  List<HistoryView> listHistory({int limit = 50});

  void clearHistory();

  Future<SyncReport> syncIndex(
      {bool incremental = false, bool offline = false});

  /// 首页模块快照（统计 / 最新发现 / 全站通告 / 最近创建 / 最近编辑）。
  ///
  /// 单次请求；`offline` 时返回 null，不排队。受限词条在返回前被剔除（HO-5）。
  Future<HomeSnapshot?> fetchHome({bool offline = false});

  /// 上次成功保存的首页快照；没有或已损坏时返回 null。
  ///
  /// 快照跨进程保留，用于预算耗尽或离线时继续浏览首页模块。
  HomeSnapshot? cachedHome();

  /// 保存首页快照。调用方必须先剔除受限词条。
  void saveHome(HomeSnapshot snapshot);

  /// 从本地索引随机取一个可展示词条；不产生网络请求。
  ArticleIndexEntry? randomArticle();

  /// 本地探索：按媒体类型、发现状态或标签浏览，只读索引。
  List<ArticleIndexEntry> browseArticles({
    MediaType? mediaType,
    MediaStatus? status,
    String? tag,
    int limit = 30,
    int offset = 0,
  });

  /// 本地索引的媒体类型、状态与标签分布；用于探索页入口计数。
  Map<String, int> mediaTypeCounts();
  Map<String, int> statusCounts();
  Map<String, int> tagCounts({int limit = 60});

  /// 已缓存正文的词条（P4-05「已缓存」）。
  List<ArticleIndexEntry> listCached({int limit = 100});

  /// 论坛动态（`/feed/forum/posts.xml`）；`offline` 时返回 null。
  Future<ForumFeedSnapshot?> fetchForumFeed({bool offline = false});

  /// 按容量上限淘汰最久未抓取的正文缓存；收藏词豁免。返回删除条数。
  int evictCache({int maxDocuments = 200});

  /// 回收已删除页并返回回收后的数据库体积（用户主动清理后调用）。
  int vacuum();

  /// 诊断快照，CLI `stats` / `doctor` 使用。
  Map<String, Object?> stats();

  void close();
}

/// 默认实现。
class LmWikiRepositoryImpl implements LmWikiRepository {
  LmWikiRepositoryImpl({
    required LmWikiDatabase database,
    required RequestScheduler scheduler,
    required SyncCoordinator sync,
    required RequestBudget budget,
    Clock clock = const SystemClock(),
  })  : _db = database,
        _scheduler = scheduler,
        _sync = sync,
        _budget = budget,
        _clock = clock,
        _search = SearchService(database);

  final LmWikiDatabase _db;
  final RequestScheduler _scheduler;
  final SyncCoordinator _sync;
  final RequestBudget _budget;
  final Clock _clock;
  final SearchService _search;

  @override
  Future<SearchResults> search(SearchQuery query) async =>
      _search.search(query);

  @override
  Future<ArticleView> openArticle(String slug, {bool offline = false}) async {
    return _viewOf(await _sync.open(slug, offline: offline), fallbackSlug: slug);
  }

  @override
  Future<ArticleView> revalidateArticle(
    String slug, {
    bool force = false,
    bool offline = false,
  }) async {
    if (offline) return openArticle(slug, offline: true);
    return _viewOf(
      await _sync.revalidate(slug, force: force),
      fallbackSlug: slug,
    );
  }

  @override
  Future<ArticleView> fetchPage(String slug) async {
    return _viewOf(
      await _sync.fetchStandalone(slug),
      fallbackSlug: slug,
    );
  }

  ArticleView _viewOf(ArticleOutcome outcome, {required String fallbackSlug}) {
    final entry = outcome.entry;
    final slug = entry?.slug ?? fallbackSlug;
    switch (outcome.kind) {
      case ArticleOutcomeKind.cached:
      case ArticleOutcomeKind.fetched:
        final article = outcome.article!;
        return FullArticleView(
          slug: article.slug,
          title: article.title ?? entry?.title ?? article.slug,
          tags: article.tags,
          articleId: entry?.id ?? 0,
          blocks: article.blocks,
          cached: outcome.kind == ArticleOutcomeKind.cached,
          fetchedAt: article.fetchedAt,
          sourceUrl: article.url,
          metadata: article.metadata,
          notice: outcome.message,
          stale: outcome.errorCode != null,
          errorCode: outcome.errorCode,
          discussionUrl: article.discussionUrl,
          discussionCount: article.discussionCount,
          contentHash: article.contentHash,
          needsRefresh: outcome.needsRevalidate,
        );
      case ArticleOutcomeKind.restricted:
        return RestrictedArticleView(
          slug: slug,
          title: entry?.title ?? slug,
          tags: entry?.tags ?? const <String>[],
          reasons: outcome.reasons,
          sourceUrl: 'https://lostmedia.wikidot.com$slug',
        );
      case ArticleOutcomeKind.missing:
        return MissingArticleView(
          slug: slug,
          title: entry?.title ?? '',
          tags: entry?.tags ?? const <String>[],
          message: outcome.message ?? '词条不存在',
        );
      case ArticleOutcomeKind.degraded:
        return MissingArticleView(
          slug: slug,
          title: entry?.title ?? '',
          tags: entry?.tags ?? const <String>[],
          message: outcome.message ?? '暂时无法获取',
          degraded: true,
          errorCode: outcome.errorCode,
        );
    }
  }

  @override
  String? canonicalSlug({required String slug, int? pageId}) {
    if (pageId != null) {
      final byPage = _db.findIndexByPageId(pageId);
      if (byPage != null) return byPage.slug;
    }
    final normalized = slug.startsWith('/') ? slug : '/$slug';
    return _db.findIndexBySlug(normalized)?.slug;
  }

  @override
  List<BookmarkView> listBookmarks() {
    return _db.listBookmarks().map((Bookmark bookmark) {
      final entry = _db.findIndexBySlug(bookmark.slugAtSave);
      return BookmarkView(bookmark: bookmark, entry: entry);
    }).toList(growable: false);
  }

  @override
  bool toggleBookmark(String slug, {String? note}) {
    final entry = _db.findIndexBySlug(slug.startsWith('/') ? slug : '/$slug');
    if (entry == null || entry.id == null) {
      throw StateError('词条不在索引中，无法收藏');
    }
    if (_db.isBookmarked(entry.id!)) {
      _db.removeBookmark(entry.id!);
      return false;
    }
    _db.addBookmark(entry.id!, note: note);
    return true;
  }

  @override
  List<HistoryView> listHistory({int limit = 50}) {
    return _db.listHistory(limit: limit).map((ReadingHistoryEntry entry) {
      final slug = _slugOf(entry.articleId);
      final index = slug == null ? null : _db.findIndexBySlug(slug);
      return HistoryView(entry: entry, index: index);
    }).toList(growable: false);
  }

  String? _slugOf(int articleId) {
    final rows = _db.raw.select(
        'SELECT slug FROM article_index WHERE id = ?', <Object?>[articleId]);
    return rows.isEmpty ? null : rows.first['slug'] as String?;
  }

  @override
  void clearHistory() => _db.clearHistory();

  @override
  Future<SyncReport> syncIndex(
      {bool incremental = false, bool offline = false}) async {
    if (offline) {
      return SyncReport(
        phase: incremental ? SyncPhase.incremental : SyncPhase.bootstrap,
        outcome: SyncOutcome.skipped,
        requests: 0,
        message: '离线模式，跳过同步',
      );
    }
    return incremental ? _sync.incremental() : _sync.bootstrap(force: true);
  }

  @override
  Future<HomeSnapshot?> fetchHome({bool offline = false}) async {
    if (offline) return null;
    final uri = Uri.parse('https://lostmedia.wikidot.com/');
    final response = await _scheduler.fetch(
      HttpRequestSpec(url: uri, kind: ResourceKind.other),
    );
    if (response.statusCode != 200) {
      throw HttpStatusError(response.statusCode, uri: uri);
    }
    final snapshot = HomeAdapter().parse(
      _decode(response.bodyBytes),
      baseUrl: uri,
      fetchedAt: _clock.now().toUtc(),
    );
    return _filterRestricted(snapshot);
  }

  static const String _homeSnapshotKey = 'home_snapshot_v1';

  @override
  HomeSnapshot? cachedHome() {
    final raw = _db.getSyncState(_homeSnapshotKey);
    if (raw == null) return null;
    final decoded = decodeHomeSnapshot(raw);
    // 旧快照可能包含后来被分级为受限的词条，读取时按当前索引再过滤一次。
    return decoded == null ? null : _filterRestricted(decoded);
  }

  @override
  void saveHome(HomeSnapshot snapshot) {
    _db.setSyncState(_homeSnapshotKey, encodeHomeSnapshot(snapshot));
    // 首页最近编辑 / 最新发现是上游变化的可靠信号：
    // 对应缓存若已存在，下次打开时先验证，避免继续读旧版正文。
    for (final edit in snapshot.recentEdits) {
      _db.markDocumentNeedsRevalidate(edit.slug);
    }
    for (final found in snapshot.found) {
      _db.markDocumentNeedsRevalidate(found.slug);
    }
    for (final created in snapshot.recentCreated) {
      _db.markDocumentNeedsRevalidate(created.slug);
    }
  }

  /// 受限词条不得出现在首页任何模块（HO-5）。
  HomeSnapshot _filterRestricted(HomeSnapshot snapshot) {
    bool blocked(String slug) =>
        _db.findIndexBySlug(slug)?.tier.isBlocked ?? false;

    return HomeSnapshot(
      stats: snapshot.stats,
      found: snapshot.found
          .where((HomeFoundEntry entry) => !blocked(entry.slug))
          .toList(growable: false),
      notices: snapshot.notices,
      recentCreated: snapshot.recentCreated
          .where((HomeRecentCreated entry) => !blocked(entry.slug))
          .toList(growable: false),
      recentEdits: snapshot.recentEdits
          .where((HomeRecentEdit entry) => !blocked(entry.slug))
          .toList(growable: false),
      fetchedAt: snapshot.fetchedAt,
      sourceUrl: snapshot.sourceUrl,
      missingModules: snapshot.missingModules,
    );
  }

  static String _decode(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return latin1.decode(bytes);
    }
  }

  @override
  ArticleIndexEntry? randomArticle() => _db.randomNormalIndexEntry();

  @override
  List<ArticleIndexEntry> browseArticles({
    MediaType? mediaType,
    MediaStatus? status,
    String? tag,
    int limit = 30,
    int offset = 0,
  }) => _db.browseIndex(
    mediaType: mediaType,
    status: status,
    tag: tag,
    limit: limit,
    offset: offset,
  );

  @override
  Map<String, int> mediaTypeCounts() => _db.mediaTypeCounts();

  @override
  Map<String, int> statusCounts() => _db.statusCounts();

  @override
  Map<String, int> tagCounts({int limit = 60}) =>
      _db.tagCounts(limit: limit);

  @override
  List<ArticleIndexEntry> listCached({int limit = 100}) =>
      _db.listCachedIndex(limit: limit);

  @override
  Future<ForumFeedSnapshot?> fetchForumFeed({bool offline = false}) async {
    if (offline) return null;
    final uri = Uri.parse('https://lostmedia.wikidot.com/feed/forum/posts.xml');
    final response = await _scheduler.fetch(
      HttpRequestSpec(url: uri, kind: ResourceKind.other),
    );
    if (response.statusCode != 200) {
      throw HttpStatusError(response.statusCode, uri: uri);
    }
    return ForumFeedAdapter().parse(
      _decode(response.bodyBytes),
      baseUrl: uri,
      fetchedAt: _clock.now().toUtc(),
    );
  }

  @override
  int evictCache({int maxDocuments = 200}) =>
      _db.evictDocuments(maxDocuments: maxDocuments);

  @override
  int vacuum() => _db.vacuum();

  @override
  Map<String, Object?> stats() => <String, Object?>{
        ..._db.diagnostics(),
        'indexIndexedAt': _db.syncIndexedAt?.toUtc().toIso8601String(),
        'sitemapFetchedAt': _db.getSyncState('sitemap_fetched_at'),
        'lastIncrementalAt': _db.getSyncState('last_incremental_at'),
        'cacheBytes': _db.fileSizeBytes,
        'budgetDay': _budget.currentDay,
        'budgetUsed': _budget.used,
        'budgetLimit': _budget.dailyLimit ?? 0,
        'budgetEnabled': _budget.enabled,
        'requestsThisSession': _scheduler.attempts,
        'queueLength': _scheduler.queueLength,
        'clock': _clock.now().toUtc().toIso8601String(),
      };

  @override
  void close() {
    _scheduler.close();
    _db.close();
  }
}
