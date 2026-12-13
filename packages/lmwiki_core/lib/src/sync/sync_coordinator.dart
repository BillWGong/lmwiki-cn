/// 同步协调器：Bootstrap、增量、按需抓取。
///
/// 预算与并发由 [RequestScheduler] 统一执行；本文件不直接发请求。
/// 任何失败都不得清空旧索引或已缓存正文（`docs/SYNC_SPEC.md` 第 6 节）。
library;

import 'dart:convert';

import '../database/lmwiki_database.dart';
import '../models/article_document.dart';
import '../models/entities.dart';
import '../models/enums.dart';
import '../models/errors.dart';
import '../models/json_support.dart';
import '../network/clock.dart';
import '../network/http_transport.dart';
import '../network/request_scheduler.dart';
import '../parser/article_html_parser.dart';
import '../policy/content_policy.dart';
import '../upstream/article_adapter.dart';
import '../upstream/article_index_adapter.dart';
import '../upstream/sitemap_adapter.dart';

/// 同步阶段结果。
enum SyncOutcome { ok, skipped, partial, failed }

/// 同步报告。
final class SyncReport {
  const SyncReport({
    required this.phase,
    required this.outcome,
    required this.requests,
    this.indexed = 0,
    this.inserted = 0,
    this.updated = 0,
    this.stale = 0,
    this.candidates = 0,
    this.succeeded = 0,
    this.failed = 0,
    this.message,
    this.errorCode,
  });

  final SyncPhase phase;
  final SyncOutcome outcome;
  final int requests;
  final int indexed;
  final int inserted;
  final int updated;
  final int stale;
  final int candidates;
  final int succeeded;
  final int failed;
  final String? message;

  /// 失败的稳定错误码（如 `network_unavailable`、`timeout`、`http_503`）。
  ///
  /// UI 只据此区分断网与站点故障，不解析 [message]。
  final String? errorCode;

  Map<String, Object?> toJson() => <String, Object?>{
        'phase': phase.wire,
        'outcome': outcome.name,
        'requests': requests,
        'indexed': indexed,
        'inserted': inserted,
        'updated': updated,
        'stale': stale,
        'candidates': candidates,
        'succeeded': succeeded,
        'failed': failed,
        if (message != null) 'message': message,
        if (errorCode != null) 'errorCode': errorCode,
      };
}

/// 按需打开结果。
enum ArticleOutcomeKind { cached, fetched, restricted, missing, degraded }

final class ArticleOutcome {
  const ArticleOutcome({
    required this.kind,
    this.article,
    this.entry,
    this.reasons = const <String>[],
    this.message,
    this.errorCode,
    this.needsRevalidate = false,
  });

  final ArticleOutcomeKind kind;
  final ArticleDocument? article;
  final ArticleIndexEntry? entry;
  final List<String> reasons;
  final String? message;

  /// 降级 / 回退时的稳定错误码，便于 UI 区分断网、超时与站点故障。
  final String? errorCode;

  /// 缓存可用但已知可能需要验证更新（首页最近编辑、sitemap 水位或 TTL）。
  final bool needsRevalidate;
}

/// 同步协调器。
class SyncCoordinator {
  SyncCoordinator({
    required LmWikiDatabase database,
    required RequestScheduler scheduler,
    required Uri baseUrl,
    ArticleIndexAdapter indexAdapter = const ArticleIndexAdapter(),
    SitemapAdapter sitemapAdapter = const SitemapAdapter(),
    ArticleHtmlParser parser = const ArticleHtmlParser(),
    ContentPolicy policy = const ContentPolicy(),
    Clock clock = const SystemClock(),
  })  : _db = database,
        _scheduler = scheduler,
        _baseUrl = baseUrl,
        _indexAdapter = indexAdapter,
        _sitemapAdapter = sitemapAdapter,
        _policy = policy,
        _clock = clock,
        _articleAdapter = ArticleAdapter(
          scheduler: scheduler,
          baseUrl: baseUrl,
          parser: parser,
          clock: clock,
        );

  final LmWikiDatabase _db;
  final RequestScheduler _scheduler;
  final Uri _baseUrl;
  final ArticleIndexAdapter _indexAdapter;
  final SitemapAdapter _sitemapAdapter;
  final ContentPolicy _policy;
  final Clock _clock;
  final ArticleAdapter _articleAdapter;

  static const Duration _indexTtl = Duration(hours: 24);

  /// 缓存正文的默认新鲜期。超过后再次打开会在展示缓存的同时静默验证。
  static const Duration articleRevalidateInterval = Duration(minutes: 10);

  /// 同一词条正在进行的重新验证请求（并发合并）。
  final Map<String, Future<ArticleOutcome>> _revalidating =
      <String, Future<ArticleOutcome>>{};

  /// 首启 / 过期后的轻量同步：`/all:all` + sitemap.xml（≤2 请求）。
  Future<SyncReport> bootstrap({bool force = false}) async {
    final indexedAt = _db.syncIndexedAt;
    if (!force &&
        indexedAt != null &&
        _clock.now().difference(indexedAt) < _indexTtl &&
        _db.countIndex() > 0) {
      return SyncReport(
          phase: SyncPhase.bootstrap,
          outcome: SyncOutcome.skipped,
          requests: 0,
          message: '索引仍新鲜');
    }
    final before = _scheduler.attempts;
    final now = _clock.now();

    final indexResponse = await _scheduler.fetch(
      HttpRequestSpec(
          url: _baseUrl.resolve('/all:all'),
          kind: ResourceKind.articleIndex,
          maxBytes: 2 * 1024 * 1024),
      priority: RequestPriority.syncBackground,
    );
    final snapshot = _indexAdapter.parse(
      utf8.decode(indexResponse.bodyBytes, allowMalformed: true),
      baseUrl: _baseUrl,
      fetchedAt: now,
    );

    final entries = snapshot.articles.map((IndexedArticle article) {
      final decision = _policy.evaluate(article.tags);
      final mapping = const TagMapper().map(article.tags);
      return ArticleIndexEntry(
        slug: article.slug,
        title: article.title,
        tags: article.tags,
        primaryStatus: mapping.primaryStatus,
        sourceStatus: mapping.sourceStatus,
        existenceStatus: mapping.existenceStatus,
        mediaType: mapping.mediaType,
        tier: decision.tier,
        indexedAt: now,
        lastSeenInIndex: now,
      );
    }).toList(growable: false);

    final result =
        _db.replaceIndexSnapshot(entries, snapshotAt: now, phase: 'bootstrap');
    _applyRestrictionsFromIndex();
    _db.setSyncState('index_indexed_at', now.toUtc().toIso8601String());

    var requests = _scheduler.attempts - before;
    var outcome = SyncOutcome.ok;
    String? message;
    String? errorCode;
    try {
      final sitemap = await _fetchSitemap();
      _db.updateLastModifiedHints(<String, DateTime?>{
        for (final entry in sitemap.entries.values)
          entry.slug: entry.lastModified,
      });
      _db.setSyncState(
          'sitemap_fetched_at', _clock.now().toUtc().toIso8601String());
      requests = _scheduler.attempts - before;
      message =
          'sitemap ${sitemap.entries.length} 条，${sitemap.withLastModified} 条带 lastmod';
    } on LmWikiError catch (error) {
      // sitemap 失败不影响索引；保留旧水位。
      outcome = SyncOutcome.partial;
      errorCode = error.code;
      message = 'sitemap 同步失败：${error.code}';
      requests = _scheduler.attempts - before;
    }

    return SyncReport(
      phase: SyncPhase.bootstrap,
      outcome: outcome,
      requests: requests,
      indexed: result.total,
      inserted: result.inserted,
      updated: result.updated,
      stale: result.markedStale,
      message: message,
      errorCode: errorCode,
    );
  }

  /// 增量：sitemap 作为变更水位，单次最多 [maxArticles] 篇。
  Future<SyncReport> incremental({int maxArticles = 40}) async {
    final before = _scheduler.attempts;
    final SitemapSnapshot sitemap;
    try {
      sitemap = await _fetchSitemap();
    } on LmWikiError catch (error) {
      return SyncReport(
        phase: SyncPhase.incremental,
        outcome: SyncOutcome.failed,
        requests: _scheduler.attempts - before,
        message: 'sitemap 失败：${error.code}',
        errorCode: error.code,
      );
    }

    final indexEntries = _db.listIndex(limit: 5000);
    if (indexEntries.isEmpty) {
      return SyncReport(
        phase: SyncPhase.incremental,
        outcome: SyncOutcome.skipped,
        requests: _scheduler.attempts - before,
        message: '索引为空，需要先 bootstrap',
      );
    }

    final candidates = <ArticleIndexEntry>[];
    final removed = <String>[];
    for (final entry in indexEntries) {
      final remote = sitemap.entries[entry.slug];
      if (remote == null) {
        removed.add(entry.slug);
        continue;
      }
      final remoteTime = remote.lastModified;
      if (remoteTime == null) continue;
      final localTime = entry.lastModifiedHint;
      if (localTime == null || remoteTime.isAfter(localTime)) {
        candidates.add(entry);
      }
    }

    // 防止把 sitemap 截断误判为「大量删除」。
    if (removed.length > indexEntries.length * 0.1) {
      return SyncReport(
        phase: SyncPhase.incremental,
        outcome: SyncOutcome.failed,
        requests: _scheduler.attempts - before,
        message: 'sitemap 缺少 ${removed.length}/${indexEntries.length} 条，疑似截断',
      );
    }

    var succeeded = 0;
    var failed = 0;
    String? lastErrorCode;
    for (final entry in candidates.take(maxArticles)) {
      try {
        final outcome = await _refreshArticle(entry,
            priority: RequestPriority.syncBackground);
        if (outcome.kind == ArticleOutcomeKind.restricted) {
          succeeded += 1;
        } else if (outcome.kind == ArticleOutcomeKind.fetched ||
            outcome.kind == ArticleOutcomeKind.cached) {
          succeeded += 1;
        } else {
          failed += 1;
        }
      } on LmWikiError catch (error) {
        // 单篇失败不回滚其它结果，也不推进该篇水位。
        failed += 1;
        lastErrorCode = error.code;
      }
    }

    if (removed.isNotEmpty) {
      _db.applyIndexChanges(
          upserts: const <ArticleIndexEntry>[],
          removedSlugs: removed,
          snapshotAt: _clock.now());
    }
    _db.setSyncState(
        'last_incremental_at', _clock.now().toUtc().toIso8601String());
    _db.setSyncState(
        'sitemap_fetched_at', _clock.now().toUtc().toIso8601String());

    return SyncReport(
      phase: SyncPhase.incremental,
      outcome: failed == 0 ? SyncOutcome.ok : SyncOutcome.partial,
      requests: _scheduler.attempts - before,
      candidates: candidates.length,
      succeeded: succeeded,
      failed: failed,
      message: removed.isEmpty
          ? null
          : '${removed.length} 条在 sitemap 中消失，已标记 missing',
      errorCode: lastErrorCode,
    );
  }

  /// 按需打开。索引中不存在的 slug 不抓取（保守）。
  Future<ArticleOutcome> open(String slug, {bool offline = false}) async {
    var normalized = slug.startsWith('/') ? slug : '/$slug';
    final alias = _db.resolveAlias(normalized);
    if (alias != null) normalized = alias;

    final entry = _db.findIndexBySlug(normalized);
    if (entry == null) {
      return ArticleOutcome(
          kind: ArticleOutcomeKind.missing, message: '词条不在索引中');
    }
    final restriction = _db.getRestriction(entry.id!);
    if (entry.tier.isBlocked || (restriction?.isBlocked ?? false)) {
      return ArticleOutcome(
        kind: ArticleOutcomeKind.restricted,
        entry: entry,
        reasons: restriction?.reasons ?? const <String>['tag_rule'],
      );
    }
    final cached = _db.loadDocument(slug: normalized);
    if (cached != null &&
        cached.parserVersion == ArticleDocument.currentParserVersion) {
      _db.recordRead(entry.id!, scrollProgress: null);
      return ArticleOutcome(
        kind: ArticleOutcomeKind.cached,
        article: cached,
        entry: entry,
        needsRevalidate: _needsRevalidate(entry, cached),
      );
    }
    if (offline) {
      return ArticleOutcome(
        kind: ArticleOutcomeKind.degraded,
        entry: entry,
        message: '离线模式且没有可用缓存',
        errorCode: 'network_unavailable',
      );
    }

    try {
      return await _refreshArticle(entry,
          priority: RequestPriority.userInteractive);
    } on LmWikiError catch (error) {
      final fallback = _db.loadDocument(slug: normalized);
      if (fallback != null) {
        return ArticleOutcome(
          kind: ArticleOutcomeKind.cached,
          article: fallback,
          entry: entry,
          message: '在线更新失败，展示缓存：${error.code}',
          errorCode: error.code,
        );
      }
      return ArticleOutcome(
        kind: ArticleOutcomeKind.degraded,
        entry: entry,
        message: error.code,
        errorCode: error.code,
      );
    }
  }

  /// 验证已缓存词条是否更新。
  ///
  /// 与 [open] 的区别：缓存新鲜且没有已知变更时直接返回，不发请求；
  /// 需要验证时复用同一请求（并发合并），失败保留旧缓存。
  /// 强制刷新（下拉刷新、从编辑页返回）传 [force]。
  Future<ArticleOutcome> revalidate(
    String slug, {
    bool force = false,
    bool offline = false,
    RequestPriority priority = RequestPriority.userInteractive,
  }) async {
    var normalized = slug.startsWith('/') ? slug : '/$slug';
    final alias = _db.resolveAlias(normalized);
    if (alias != null) normalized = alias;

    final entry = _db.findIndexBySlug(normalized);
    if (entry == null) {
      return const ArticleOutcome(
          kind: ArticleOutcomeKind.missing, message: '词条不在索引中');
    }
    final restriction = _db.getRestriction(entry.id!);
    if (entry.tier.isBlocked || (restriction?.isBlocked ?? false)) {
      return ArticleOutcome(
        kind: ArticleOutcomeKind.restricted,
        entry: entry,
        reasons: restriction?.reasons ?? const <String>['tag_rule'],
      );
    }
    final cached = _db.loadDocument(slug: normalized);
    if (cached == null) {
      return await open(normalized, offline: offline);
    }
    if (offline) {
      return ArticleOutcome(
        kind: ArticleOutcomeKind.cached,
        article: cached,
        entry: entry,
        message: '离线，展示本地缓存',
        errorCode: 'network_unavailable',
        needsRevalidate: true,
      );
    }
    if (!force && !_needsRevalidate(entry, cached)) {
      return ArticleOutcome(
          kind: ArticleOutcomeKind.cached, article: cached, entry: entry);
    }
    final pending = _revalidating[normalized];
    if (pending != null) return pending;

    final future = _revalidateNow(entry, cached, priority: priority);
    _revalidating[normalized] = future;
    try {
      return await future;
    } finally {
      _revalidating.remove(normalized)?.ignore();
    }
  }

  /// 不受索引约束地读取一个公开站内页面（全站通告等特殊页面）。
  ///
  /// 与正文缓存的区别：不写入 article_index / article_document，
  /// 每次打开只请求一次；受限标签同样在解析后拦截。
  Future<ArticleOutcome> fetchStandalone(String slug) async {
    var normalized = slug.startsWith('/') ? slug : '/$slug';
    final alias = _db.resolveAlias(normalized);
    if (alias != null) normalized = alias;
    final entry = _db.findIndexBySlug(normalized);
    try {
      final document = await _articleAdapter.fetch(
        normalized,
        priority: RequestPriority.userInteractive,
      );
      final decision = _policy.evaluate(document.tags);
      if (decision.restricted) {
        return ArticleOutcome(
          kind: ArticleOutcomeKind.restricted,
          entry: entry,
          reasons: decision.reasons,
        );
      }
      return ArticleOutcome(
        kind: ArticleOutcomeKind.fetched,
        article: document,
        entry: entry,
      );
    } on LmWikiError catch (error) {
      return ArticleOutcome(
        kind: ArticleOutcomeKind.degraded,
        entry: entry,
        message: error.code,
        errorCode: error.code,
      );
    }
  }

  /// 判断缓存是否需要验证：已知变更优先，其次水位与新鲜期。
  bool _needsRevalidate(ArticleIndexEntry entry, ArticleDocument document) {
    if (document.parserVersion != ArticleDocument.currentParserVersion) {
      return true;
    }
    final id = entry.id;
    if (id != null && _db.documentNeedsRevalidate(id)) return true;
    final hint = entry.lastModifiedHint;
    if (hint != null &&
        hint.isAfter(document.fetchedAt.add(const Duration(minutes: 2)))) {
      return true;
    }
    return _clock.now().difference(document.fetchedAt) >
        articleRevalidateInterval;
  }

  Future<ArticleOutcome> _revalidateNow(
    ArticleIndexEntry entry,
    ArticleDocument cached, {
    required RequestPriority priority,
  }) async {
    try {
      return await _refreshArticle(entry, priority: priority);
    } on LmWikiError catch (error) {
      if (error is HttpStatusError &&
          (error.statusCode == 404 || error.statusCode == 410)) {
        // 上游确认删除 / 不可访问：只失效正文，保留索引、收藏与历史。
        final id = entry.id;
        if (id != null) _db.deleteDocument(id);
        _db.applyIndexChanges(
          upserts: const <ArticleIndexEntry>[],
          removedSlugs: <String>[entry.slug],
          snapshotAt: _clock.now(),
        );
        return ArticleOutcome(
          kind: ArticleOutcomeKind.missing,
          entry: _db.findIndexBySlug(entry.slug),
          message: '词条已被删除或不再可访问',
        );
      }
      // 网络失败、超时、站点故障与预算不足都不得覆盖有效缓存。
      return ArticleOutcome(
        kind: ArticleOutcomeKind.cached,
        article: cached,
        entry: entry,
        message: '在线更新失败，展示缓存：${error.code}',
        errorCode: error.code,
        needsRevalidate: true,
      );
    }
  }

  Future<ArticleOutcome> _refreshArticle(ArticleIndexEntry entry,
      {required RequestPriority priority}) async {
    final document =
        await _articleAdapter.fetch(entry.slug, priority: priority);
    final decision = _policy.evaluate(document.tags);
    final articleId = entry.id ?? _db.findIndexBySlug(entry.slug)?.id;

    if (decision.restricted && articleId != null) {
      _db.applyRestriction(articleId, decision);
      return ArticleOutcome(
        kind: ArticleOutcomeKind.restricted,
        entry: _db.findIndexBySlug(entry.slug),
        reasons: decision.reasons,
      );
    }
    if (articleId == null) {
      throw const InvalidInputError('索引行丢失，无法保存正文');
    }
    if (document.pageId != null) {
      _db.backfillPageId(entry.slug, document.pageId!);
    }
    _db.saveDocument(document, tier: ContentTier.normal);
    _db.recordRead(articleId);
    final updated = _db.findIndexBySlug(entry.slug);
    return ArticleOutcome(
        kind: ArticleOutcomeKind.fetched, article: document, entry: updated);
  }

  Future<SitemapSnapshot> _fetchSitemap() async {
    final response = await _scheduler.fetch(
      HttpRequestSpec(
          url: _baseUrl.resolve('/sitemap.xml'),
          kind: ResourceKind.sitemap,
          maxBytes: 4 * 1024 * 1024),
      priority: RequestPriority.syncBackground,
    );
    return _sitemapAdapter
        .parse(utf8.decode(response.bodyBytes, allowMalformed: true));
  }

  void _applyRestrictionsFromIndex() {
    final restricted = _db.raw
        .select("SELECT id, tier FROM article_index WHERE tier != 'normal'");
    for (final row in restricted) {
      final id = row['id']! as int;
      final tier = decodeEnumOrDefault(
          row['tier'] as String?, ContentTier.byWire, ContentTier.unknown);
      _db.applyRestriction(
          id, TierDecision(tier: tier, reasons: <String>['tag_rule']));
    }
  }
}
