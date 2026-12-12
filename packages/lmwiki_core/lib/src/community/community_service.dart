/// 社区只读服务：论坛、成员列表与公开用户资料。
///
/// 约束（`docs/FORUM_SPEC.md` 第 5 节、`docs/USER_PROFILE_SPEC.md` 第 5 节）：
/// - 全部走统一调度器：并发 1、间隔 ≥1.2s、计入日预算；
/// - 只做内存快照：论坛 TTL 10 分钟，用户资料 TTL 1 小时，成员列表 TTL 1 小时；
/// - **不写入 SQLite**、不进入搜索索引、不预取下一页；
/// - 打开主题 = 1 次请求；词条讨论区只在用户点击时请求。
library;

import 'dart:collection';
import 'dart:convert';

import '../models/community.dart';
import '../models/errors.dart';
import '../network/cancel_token.dart';
import '../network/clock.dart';
import '../network/http_transport.dart';
import '../network/request_scheduler.dart';
import '../parser/community_html_parser.dart';
import 'community_urls.dart';

/// 社区只读服务。
class CommunityService {
  CommunityService({
    required RequestScheduler scheduler,
    required Uri baseUrl,
    Clock clock = const SystemClock(),
    this.profileTtl = const Duration(hours: 1),
    this.forumTtl = const Duration(minutes: 10),
    this.profileCacheLimit = 50,
    this.threadCacheLimit = 20,
  })  : _scheduler = scheduler,
        _baseUrl = baseUrl,
        _clock = clock;

  final RequestScheduler _scheduler;
  final Uri _baseUrl;
  final Clock _clock;
  final Duration profileTtl;
  final Duration forumTtl;
  final int profileCacheLimit;
  final int threadCacheLimit;

  static const CommunityHtmlParser _parser = CommunityHtmlParser();

  final LinkedHashMap<String, _Entry<UserProfile>> _profiles =
      LinkedHashMap<String, _Entry<UserProfile>>();
  final LinkedHashMap<String, _Entry<ForumCategoryPage>> _categories =
      LinkedHashMap<String, _Entry<ForumCategoryPage>>();
  final LinkedHashMap<int, _Entry<ForumThread>> _threads =
      LinkedHashMap<int, _Entry<ForumThread>>();
  _Entry<ForumIndex>? _forumIndex;
  _Entry<MembersPage>? _members;

  /// 论坛首页；失败时有旧快照则回退。
  Future<ForumIndex> loadForumIndex({
    bool offline = false,
    bool force = false,
  }) async {
    final cached = _forumIndex;
    if (offline) {
      if (cached != null) return cached.value;
      throw const NetworkUnavailableError(message: '离线，无法加载论坛');
    }
    if (!force && cached != null && !_expired(cached.fetchedAt, forumTtl)) {
      return cached.value;
    }
    try {
      final response = await _fetch(CommunityUrls.forumIndexUrl(_baseUrl));
      final index = _parser.parseForumIndex(
        _decode(response),
        baseUrl: _baseUrl,
        fetchedAt: _clock.now(),
      );
      _forumIndex = _Entry<ForumIndex>(index, index.fetchedAt);
      return index;
    } catch (_) {
      if (cached != null) return cached.value;
      rethrow;
    }
  }

  /// 板块页（20 主题/页）。
  Future<ForumCategoryPage> loadCategory(
    int id, {
    int page = 1,
    bool offline = false,
    bool force = false,
    CancelToken? cancelToken,
  }) async {
    if (id <= 0) throw const InvalidInputError('板块编号无效');
    final key = '$id:$page';
    final cached = _categories[key];
    if (offline) {
      if (cached != null) return cached.value;
      throw const NetworkUnavailableError(message: '离线，无法加载板块');
    }
    if (!force && cached != null && !_expired(cached.fetchedAt, forumTtl)) {
      return cached.value;
    }
    try {
      final url = CommunityUrls.categoryUrl(_baseUrl, id, page: page);
      final response = await _fetch(url, cancelToken: cancelToken);
      final result = _parser.parseCategory(
        _decode(response),
        url: url,
        expectedId: id,
        fetchedAt: _clock.now(),
      );
      _put(_categories, key, result, result.fetchedAt, 60);
      return result;
    } catch (_) {
      if (cached != null) return cached.value;
      rethrow;
    }
  }

  /// 主题正文；一次请求返回全部帖子。
  Future<ForumThread> loadThread(
    int id, {
    bool offline = false,
    bool force = false,
    CancelToken? cancelToken,
  }) async {
    if (id <= 0) throw const InvalidInputError('主题编号无效');
    final cached = _threads[id];
    if (offline) {
      if (cached != null) return cached.value;
      throw const NetworkUnavailableError(message: '离线，无法加载讨论内容');
    }
    if (!force && cached != null && !_expired(cached.fetchedAt, forumTtl)) {
      return cached.value;
    }
    try {
      final url = CommunityUrls.threadUrl(_baseUrl, id);
      final response = await _fetch(url, cancelToken: cancelToken);
      final thread = _parser.parseThread(
        _decode(response),
        url: url,
        expectedId: id,
        fetchedAt: _clock.now(),
      );
      _put(_threads, id, thread, thread.fetchedAt, threadCacheLimit);
      return thread;
    } catch (_) {
      if (cached != null) return cached.value;
      rethrow;
    }
  }

  /// 公开用户资料。
  ///
  /// 没有 `profileUrl` 时直接拒绝：不从用户名拼接地址。
  Future<UserProfile> loadUserProfile(
    UserReference ref, {
    bool offline = false,
    CancelToken? cancelToken,
  }) async {
    final raw = ref.profileUrl;
    final url = raw == null ? null : CommunityUrls.resolveProfile(raw);
    if (url == null) {
      throw const InvalidInputError('没有可用的用户主页地址');
    }
    final key = url.toString();
    final cached = _profiles[key];
    if (offline) {
      if (cached != null) return cached.value;
      throw const NetworkUnavailableError(message: '离线，无法加载用户资料');
    }
    if (cached != null && !_expired(cached.fetchedAt, profileTtl)) {
      return cached.value;
    }
    try {
      final response = await _fetch(url, cancelToken: cancelToken);
      var profile = _parser.parseUserProfile(
        _decode(response),
        url: url,
        requestedName: ref.name,
        fetchedAt: _clock.now(),
      );
      profile = await _withMembership(profile, offline: offline);
      _put(_profiles, key, profile, profile.fetchedAt, profileCacheLimit);
      return profile;
    } catch (_) {
      if (cached != null) return cached.value;
      rethrow;
    }
  }

  /// 成员身份与加入时间：只读成员列表第一页，失败不影响资料主体。
  Future<UserProfile> _withMembership(
    UserProfile profile, {
    required bool offline,
  }) async {
    final members = await _loadMembers(offline: offline);
    if (members == null) return profile;
    final joined = members.joinedAt[profile.ref.name.toLowerCase()];
    if (joined == null) return profile;
    return profile.copyWith(
      joinedSiteAt: joined,
      isSiteMember: true,
      provenance: <String, String>{
        ...profile.provenance,
        'joinedSiteAt': 'members',
        'isSiteMember': 'members',
      },
    );
  }

  Future<MembersPage?> _loadMembers({required bool offline}) async {
    final cached = _members;
    if (offline) return cached?.value;
    if (cached != null && !_expired(cached.fetchedAt, profileTtl)) {
      return cached.value;
    }
    try {
      final response = await _fetch(CommunityUrls.membersUrl(_baseUrl));
      final page = _parser.parseMembers(
        _decode(response),
        fetchedAt: _clock.now(),
      );
      _members = _Entry<MembersPage>(page, page.fetchedAt);
      return page;
    } catch (_) {
      // 成员列表是资料页的附加块；失败时保持「未知」，不显示「非成员」。
      return cached?.value;
    }
  }

  Future<HttpResponseData> _fetch(Uri url, {CancelToken? cancelToken}) {
    return _scheduler.fetch(
      HttpRequestSpec(
        url: url,
        kind: ResourceKind.other,
        maxBytes: 4 * 1024 * 1024,
      ),
      cancelToken: cancelToken,
    );
  }

  static String _decode(HttpResponseData response) {
    final contentType = response.headers['content-type'] ?? '';
    if (contentType.isNotEmpty && !contentType.toLowerCase().contains('html')) {
      throw ParseFailureError(
        message: '社区页面响应不是 HTML',
        details: <String, Object?>{'contentType': contentType},
      );
    }
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  bool _expired(DateTime fetchedAt, Duration ttl) =>
      _clock.now().difference(fetchedAt) > ttl;

  void _put<K, V>(
    LinkedHashMap<K, _Entry<V>> cache,
    K key,
    V value,
    DateTime fetchedAt,
    int limit,
  ) {
    cache.remove(key);
    cache[key] = _Entry<V>(value, fetchedAt);
    while (cache.length > limit) {
      cache.remove(cache.keys.first);
    }
  }

  /// 释放内存快照。
  void clear() {
    _profiles.clear();
    _categories.clear();
    _threads.clear();
    _forumIndex = null;
    _members = null;
  }
}

final class _Entry<T> {
  const _Entry(this.value, this.fetchedAt);

  final T value;
  final DateTime fetchedAt;
}
