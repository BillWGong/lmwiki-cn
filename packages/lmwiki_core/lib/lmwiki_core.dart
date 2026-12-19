/// LMWiki CN 数据引擎公共 API。
///
/// 该包是纯 Dart 实现：禁止依赖 Flutter，禁止依赖 Python 运行时，
/// 必须能在 `dart test` 与命令行中独立运行（`docs/adr/0004`、`docs/adr/0008`）。
library;

export 'src/community/community_service.dart' show CommunityService;
export 'src/community/community_urls.dart' show CommunityUrls;
export 'src/database/lmwiki_database.dart'
    show IndexSnapshotResult, LmWikiDatabase;
export 'src/database/schema.dart' show schemaVersion;
export 'src/media/embed_policy.dart' show EmbedPolicy, ResolvedEmbed;
export 'src/media/media_policy.dart' show ImageGateKind, MediaPolicy;
export 'src/models/article_document.dart'
    show
        ArticleDocument,
        ArticleSource,
        ParseDiagnostics,
        articleDocumentSchemaVersion;
export 'src/models/community.dart';
export 'src/models/content_block.dart';
export 'src/models/entities.dart';
export 'src/models/enums.dart';
export 'src/models/errors.dart';
export 'src/models/inline_content.dart';
export 'src/models/json_support.dart'
    show JsonFormatException, JsonMap, decodeEnumOrDefault;
export 'src/network/cancel_token.dart' show CancelToken;
export 'src/network/clock.dart' show Clock, RealSleeper, Sleeper, SystemClock;
export 'src/network/http_transport.dart'
    show
        HttpResponseData,
        HttpRequestSpec,
        HttpTransport,
        IoHttpTransport,
        ResourceKind,
        allowedHosts,
        isOfflineSocketError;
export 'src/network/request_budget.dart' show RequestBudget;
export 'src/network/request_scheduler.dart'
    show RequestLogEntry, RequestScheduler;
export 'src/parser/article_html_parser.dart'
    show ArticleHtmlParser, PageMeta, ParsedPage, parseWikidotTime;
export 'src/parser/community_html_parser.dart'
    show CommunityHtmlParser, MembersPage;
export 'src/parser/user_reference_dom.dart' show userReferenceFromElement;
export 'src/policy/content_policy.dart'
    show ContentPolicy, TagMapper, TagMapping, TierDecision;
export 'src/repository/article_repository.dart'
    show
        ArticleView,
        BookmarkView,
        FullArticleView,
        HistoryView,
        LmWikiRepository,
        LmWikiRepositoryImpl,
        MissingArticleView,
        RestrictedArticleView;
export 'src/search/search_index.dart' show buildFtsPhrase, segmentForFts;
export 'src/search/search_service.dart'
    show SearchHit, SearchLayer, SearchQuery, SearchResults, SearchService;
export 'src/sync/sync_coordinator.dart'
    show
        ArticleOutcome,
        ArticleOutcomeKind,
        SyncCoordinator,
        SyncOutcome,
        SyncReport;
export 'src/upstream/article_adapter.dart' show ArticleAdapter;
export 'src/upstream/article_index_adapter.dart'
    show
        ArticleIndexAdapter,
        ArticleIndexSnapshot,
        IndexParseStats,
        IndexedArticle;
export 'src/upstream/forum_feed_adapter.dart'
    show ForumFeedAdapter, ForumFeedItem, ForumFeedSnapshot;
export 'src/upstream/home_adapter.dart'
    show
        HomeAdapter,
        HomeFoundEntry,
        HomeNotice,
        HomeRecentCreated,
        HomeRecentEdit,
        HomeSnapshot,
        HomeStats,
        HomeUser;
export 'src/upstream/sitemap_adapter.dart'
    show SitemapAdapter, SitemapEntry, SitemapSnapshot;
