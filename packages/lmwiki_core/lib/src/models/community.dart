/// 社区只读模型：用户引用、公开资料、论坛板块/主题/帖子。
///
/// 对应 `docs/DATA_MODEL.md` 3.12、3.13、3.21；全部只在内存中展示，
/// **不写入 SQLite、不进入搜索索引、不建立用户画像**（ADR 0014、0015）。
library;

import 'content_block.dart';
import 'json_support.dart';

/// 头像来源。
///
/// Wikidot 的 `avatar.php` 地址无法区分「用户上传」与「站点默认头像」，
/// 因此只有确实没有地址时才是 [missing]；其余保持 [unknown]，不猜测。
enum UserAvatarKind {
  unknown('unknown'),
  missing('missing');

  const UserAvatarKind(this.wire);

  final String wire;

  static const Map<String, UserAvatarKind> byWire = <String, UserAvatarKind>{
    'unknown': UserAvatarKind.unknown,
    'missing': UserAvatarKind.missing,
  };
}

/// 用户轻量引用。用户名不用于拼接 URL（`USER_PROFILE_SPEC` 2.1）。
final class UserReference {
  const UserReference({
    required this.name,
    this.userId,
    this.profileUrl,
    this.avatarUrl,
    this.karmaUrl,
    this.avatarKind = UserAvatarKind.unknown,
    this.source = 'unknown',
  });

  final String name;
  final int? userId;

  /// 页面 DOM 中的 `href` 原文；为空表示不可点击，不自行拼接。
  final String? profileUrl;
  final String? avatarUrl;
  final String? karmaUrl;
  final UserAvatarKind avatarKind;

  /// `article_top_info` / `article_printuser` / `post_author` / `members_module`。
  final String source;

  bool get hasProfileLink =>
      profileUrl != null && profileUrl!.trim().isNotEmpty;

  bool get hasAvatar => avatarUrl != null && avatarUrl!.trim().isNotEmpty;

  JsonMap toJson() => <String, Object?>{
        'name': name,
        'userId': userId,
        'profileUrl': profileUrl,
        'avatarUrl': avatarUrl,
        'karmaUrl': karmaUrl,
        'avatarKind': avatarKind.wire,
        'source': source,
      };

  static UserReference fromJson(JsonMap json) => UserReference(
        name: readString(json, 'name') ?? '',
        userId: readInt(json, 'userId'),
        profileUrl: readString(json, 'profileUrl'),
        avatarUrl: readString(json, 'avatarUrl'),
        karmaUrl: readString(json, 'karmaUrl'),
        avatarKind: decodeEnumOrDefault(
          readString(json, 'avatarKind'),
          UserAvatarKind.byWire,
          UserAvatarKind.unknown,
        ),
        source: readString(json, 'source') ?? 'unknown',
      );
}

/// 一条可公开的贡献摘要。当前匿名来源拿不到，只有 API 可用时才填充。
final class UserContribution {
  const UserContribution({required this.title, required this.url});

  final String title;
  final String url;

  JsonMap toJson() => <String, Object?>{'title': title, 'url': url};

  static UserContribution fromJson(JsonMap json) => UserContribution(
        title: readString(json, 'title') ?? '',
        url: readString(json, 'url') ?? '',
      );
}

/// 公开用户资料（会话内缓存，TTL 1 小时，不落库）。
final class UserProfile {
  UserProfile({
    required this.ref,
    this.registeredAt,
    this.joinedSiteAt,
    this.introduction,
    this.country,
    this.websiteLabel,
    this.websiteUrl,
    this.accountType,
    this.karmaLevel,
    this.isSiteMember,
    List<String> siteRoles = const <String>[],
    List<UserContribution> contributions = const <UserContribution>[],
    required DateTime fetchedAt,
    Map<String, String> provenance = const <String, String>{},
  })  : siteRoles = List<String>.unmodifiable(siteRoles),
        contributions = List<UserContribution>.unmodifiable(contributions),
        fetchedAt = fetchedAt.toUtc(),
        provenance = Map<String, String>.unmodifiable(provenance);

  final UserReference ref;

  /// Wikidot 注册时间（不是加入本站时间）。
  final DateTime? registeredAt;

  /// 加入本站时间，来自 `/system:members` 第一页。
  final DateTime? joinedSiteAt;

  /// 公开介绍文本；可能为空。不包含真实姓名、联系方式。
  final String? introduction;

  /// 用户主动公开的国家或地区；只保存原文，不做推断。
  final String? country;

  /// 用户主动公开的个人网站（仅 https，且不含用户信息）。
  final String? websiteLabel;
  final String? websiteUrl;

  /// 官方账户类型（如 `free` / `pro`），保留原文。
  final String? accountType;

  /// 官方 Karma 等级原文（如 `guru`），不做翻译或数值推断。
  final String? karmaLevel;

  /// 未出现在成员列表第一页时为 null，不默认 false。
  final bool? isSiteMember;

  final List<String> siteRoles;
  final List<UserContribution> contributions;
  final DateTime fetchedAt;

  /// 字段 → 来源（`user_info` / `members` / `api`）。
  final Map<String, String> provenance;

  UserProfile copyWith({
    UserReference? ref,
    DateTime? joinedSiteAt,
    bool? isSiteMember,
    List<String>? siteRoles,
    List<UserContribution>? contributions,
    Map<String, String>? provenance,
  }) =>
      UserProfile(
        ref: ref ?? this.ref,
        registeredAt: registeredAt,
        joinedSiteAt: joinedSiteAt ?? this.joinedSiteAt,
        introduction: introduction,
        country: country,
        websiteLabel: websiteLabel,
        websiteUrl: websiteUrl,
        accountType: accountType,
        karmaLevel: karmaLevel,
        isSiteMember: isSiteMember ?? this.isSiteMember,
        siteRoles: siteRoles ?? this.siteRoles,
        contributions: contributions ?? this.contributions,
        fetchedAt: fetchedAt,
        provenance: provenance ?? this.provenance,
      );

  JsonMap toJson() => <String, Object?>{
        'ref': ref.toJson(),
        'registeredAt': registeredAt?.toUtc().toIso8601String(),
        'joinedSiteAt': joinedSiteAt?.toUtc().toIso8601String(),
        'introduction': introduction,
        'country': country,
        'websiteLabel': websiteLabel,
        'websiteUrl': websiteUrl,
        'accountType': accountType,
        'karmaLevel': karmaLevel,
        'isSiteMember': isSiteMember,
        'siteRoles': siteRoles,
        'contributions': contributions
            .map((UserContribution item) => item.toJson())
            .toList(growable: false),
        'fetchedAt': fetchedAt.toUtc().toIso8601String(),
        'provenance': provenance,
      };

  static UserProfile fromJson(JsonMap json) {
    final refRaw = json['ref'];
    return UserProfile(
      ref: refRaw is Map
          ? UserReference.fromJson(refRaw.cast<String, Object?>())
          : const UserReference(name: ''),
      registeredAt: readDateTime(json, 'registeredAt'),
      joinedSiteAt: readDateTime(json, 'joinedSiteAt'),
      introduction: readString(json, 'introduction'),
      country: readString(json, 'country'),
      websiteLabel: readString(json, 'websiteLabel'),
      websiteUrl: readString(json, 'websiteUrl'),
      accountType: readString(json, 'accountType'),
      karmaLevel: readString(json, 'karmaLevel'),
      isSiteMember: readBool(json, 'isSiteMember'),
      siteRoles: readStringList(json, 'siteRoles'),
      contributions: readObjectList(json, 'contributions')
          .map(UserContribution.fromJson)
          .toList(growable: false),
      fetchedAt: readDateTime(json, 'fetchedAt') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      provenance: _stringMap(json['provenance']),
    );
  }
}

/// 论坛分区（站点首页的「站点交流」「失传媒体」「其他」）。
final class ForumGroup {
  ForumGroup({required this.title, required List<ForumCategory> categories})
      : categories = List<ForumCategory>.unmodifiable(categories);

  final String title;
  final List<ForumCategory> categories;

  JsonMap toJson() => <String, Object?>{
        'title': title,
        'categories': categories
            .map((ForumCategory item) => item.toJson())
            .toList(growable: false),
      };

  static ForumGroup fromJson(JsonMap json) => ForumGroup(
        title: readString(json, 'title') ?? '',
        categories: readObjectList(json, 'categories')
            .map(ForumCategory.fromJson)
            .toList(growable: false),
      );
}

/// 论坛板块。
final class ForumCategory {
  const ForumCategory({
    required this.id,
    this.slug,
    required this.title,
    this.description = '',
    this.threadCount = 0,
    this.postCount = 0,
    this.lastPostAt,
    this.lastPostBy,
    this.group = '',
  });

  /// `c-` 后的数字。
  final int id;
  final String? slug;
  final String title;
  final String description;
  final int threadCount;
  final int postCount;
  final DateTime? lastPostAt;
  final UserReference? lastPostBy;
  final String group;

  JsonMap toJson() => <String, Object?>{
        'id': id,
        'slug': slug,
        'title': title,
        'description': description,
        'threadCount': threadCount,
        'postCount': postCount,
        'lastPostAt': lastPostAt?.toUtc().toIso8601String(),
        'lastPostBy': lastPostBy?.toJson(),
        'group': group,
      };

  static ForumCategory fromJson(JsonMap json) => ForumCategory(
        id: readInt(json, 'id') ?? 0,
        slug: readString(json, 'slug'),
        title: readString(json, 'title') ?? '',
        description: readString(json, 'description') ?? '',
        threadCount: readInt(json, 'threadCount') ?? 0,
        postCount: readInt(json, 'postCount') ?? 0,
        lastPostAt: readDateTime(json, 'lastPostAt'),
        lastPostBy: _userOrNull(json['lastPostBy']),
        group: readString(json, 'group') ?? '',
      );
}

/// 论坛首页快照。
final class ForumIndex {
  ForumIndex({required List<ForumGroup> groups, required DateTime fetchedAt})
      : groups = List<ForumGroup>.unmodifiable(groups),
        fetchedAt = fetchedAt.toUtc();

  final List<ForumGroup> groups;
  final DateTime fetchedAt;

  bool get isEmpty => groups.every(
        (ForumGroup group) => group.categories.isEmpty,
      );

  JsonMap toJson() => <String, Object?>{
        'groups': groups.map((ForumGroup item) => item.toJson()).toList(),
        'fetchedAt': fetchedAt.toUtc().toIso8601String(),
      };

  static ForumIndex fromJson(JsonMap json) => ForumIndex(
        groups: readObjectList(json, 'groups')
            .map(ForumGroup.fromJson)
            .toList(growable: false),
        fetchedAt: readDateTime(json, 'fetchedAt') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
}

/// 主题列表项。
final class ForumThreadSummary {
  const ForumThreadSummary({
    required this.id,
    this.slug,
    this.categoryId,
    required this.title,
    this.pinned = false,
    this.startedAt,
    this.startedBy,
    this.postCount = 0,
    this.lastPostAt,
    this.lastPostBy,
    this.summary = '',
    this.lastPostUrl,
  });

  /// `t-` 后的数字。
  final int id;
  final String? slug;
  final int? categoryId;

  /// 原样标题（可能带「置顶:」前缀）。
  final String title;
  final bool pinned;
  final DateTime? startedAt;
  final UserReference? startedBy;
  final int postCount;
  final DateTime? lastPostAt;
  final UserReference? lastPostBy;
  final String summary;
  final String? lastPostUrl;

  /// 去掉「置顶:」前缀后的展示标题。
  String get displayTitle =>
      title.replaceFirst(RegExp(r'^置顶\s*[:：]\s*'), '').trim();

  JsonMap toJson() => <String, Object?>{
        'id': id,
        'slug': slug,
        'categoryId': categoryId,
        'title': title,
        'pinned': pinned,
        'startedAt': startedAt?.toUtc().toIso8601String(),
        'startedBy': startedBy?.toJson(),
        'postCount': postCount,
        'lastPostAt': lastPostAt?.toUtc().toIso8601String(),
        'lastPostBy': lastPostBy?.toJson(),
        'summary': summary,
        'lastPostUrl': lastPostUrl,
      };

  static ForumThreadSummary fromJson(JsonMap json) => ForumThreadSummary(
        id: readInt(json, 'id') ?? 0,
        slug: readString(json, 'slug'),
        categoryId: readInt(json, 'categoryId'),
        title: readString(json, 'title') ?? '',
        pinned: readBoolOrFalse(json, 'pinned'),
        startedAt: readDateTime(json, 'startedAt'),
        startedBy: _userOrNull(json['startedBy']),
        postCount: readInt(json, 'postCount') ?? 0,
        lastPostAt: readDateTime(json, 'lastPostAt'),
        lastPostBy: _userOrNull(json['lastPostBy']),
        summary: readString(json, 'summary') ?? '',
        lastPostUrl: readString(json, 'lastPostUrl'),
      );
}

/// 板块页（含分页信息）。
final class ForumCategoryPage {
  ForumCategoryPage({
    required this.category,
    required List<ForumThreadSummary> threads,
    required this.pageIndex,
    required this.totalPages,
    required DateTime fetchedAt,
  })  : threads = List<ForumThreadSummary>.unmodifiable(threads),
        fetchedAt = fetchedAt.toUtc();

  final ForumCategory category;
  final List<ForumThreadSummary> threads;

  /// 从 1 开始。
  final int pageIndex;
  final int totalPages;
  final DateTime fetchedAt;

  JsonMap toJson() => <String, Object?>{
        'category': category.toJson(),
        'threads':
            threads.map((ForumThreadSummary item) => item.toJson()).toList(),
        'pageIndex': pageIndex,
        'totalPages': totalPages,
        'fetchedAt': fetchedAt.toUtc().toIso8601String(),
      };

  static ForumCategoryPage fromJson(JsonMap json) => ForumCategoryPage(
        category: json['category'] is Map
            ? ForumCategory.fromJson(
                (json['category']! as Map).cast<String, Object?>())
            : const ForumCategory(id: 0, title: ''),
        threads: readObjectList(json, 'threads')
            .map(ForumThreadSummary.fromJson)
            .toList(growable: false),
        pageIndex: readInt(json, 'pageIndex') ?? 1,
        totalPages: readInt(json, 'totalPages') ?? 1,
        fetchedAt: readDateTime(json, 'fetchedAt') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
}

/// 论坛帖子。
final class ForumPost {
  ForumPost({
    required this.id,
    required this.threadId,
    this.parentId,
    this.depth = 0,
    this.author,
    this.createdAt,
    this.title = '',
    List<ContentBlock> blocks = const <ContentBlock>[],
    this.permalink,
    this.editedNote,
    List<ForumPost> children = const <ForumPost>[],
  })  : blocks = List<ContentBlock>.unmodifiable(blocks),
        children = List<ForumPost>.unmodifiable(children);

  /// `post-` 后的数字。
  final int id;
  final int threadId;
  final int? parentId;

  /// 0 为顶层；超过 5 层由展示层折叠并说明。
  final int depth;
  final UserReference? author;
  final DateTime? createdAt;

  /// 原文标题（回复常为 `Re: …`）。
  final String title;
  final List<ContentBlock> blocks;

  /// 站内永久链接（若有）。
  final String? permalink;

  /// 站点显示的编辑说明原文；不推断编辑时间。
  final String? editedNote;

  /// 子回复（仅当上游 DOM 确实嵌套时存在；本站当前为平铺）。
  final List<ForumPost> children;

  JsonMap toJson() => <String, Object?>{
        'id': id,
        'threadId': threadId,
        'parentId': parentId,
        'depth': depth,
        'author': author?.toJson(),
        'createdAt': createdAt?.toUtc().toIso8601String(),
        'title': title,
        'blocks': blocks.map((ContentBlock block) => block.toJson()).toList(),
        'permalink': permalink,
        'editedNote': editedNote,
        'children': children.map((ForumPost child) => child.toJson()).toList(),
      };

  static ForumPost fromJson(JsonMap json) => ForumPost(
        id: readInt(json, 'id') ?? 0,
        threadId: readInt(json, 'threadId') ?? 0,
        parentId: readInt(json, 'parentId'),
        depth: readInt(json, 'depth') ?? 0,
        author: _userOrNull(json['author']),
        createdAt: readDateTime(json, 'createdAt'),
        title: readString(json, 'title') ?? '',
        blocks: readObjectList(json, 'blocks')
            .map(ContentBlock.fromJson)
            .toList(growable: false),
        permalink: readString(json, 'permalink'),
        editedNote: readString(json, 'editedNote'),
        children: readObjectList(json, 'children')
            .map(ForumPost.fromJson)
            .toList(growable: false),
      );
}

/// 主题正文快照。
final class ForumThread {
  ForumThread({
    required this.id,
    this.slug,
    this.categoryId,
    this.categoryTitle,
    required this.title,
    this.summary = '',
    this.startedAt,
    this.startedBy,
    required List<ForumPost> posts,
    required this.sourceUrl,
    required DateTime fetchedAt,
  })  : posts = List<ForumPost>.unmodifiable(posts),
        fetchedAt = fetchedAt.toUtc();

  final int id;
  final String? slug;
  final int? categoryId;
  final String? categoryTitle;
  final String title;
  final String summary;
  final DateTime? startedAt;
  final UserReference? startedBy;

  /// 顶层帖子；回复在 `ForumPost.children` 中（若上游嵌套）。
  final List<ForumPost> posts;
  final String sourceUrl;
  final DateTime fetchedAt;

  /// 深度优先展开后的帖子总数。
  int get postCount {
    var count = 0;
    void walk(List<ForumPost> items) {
      for (final item in items) {
        count += 1;
        walk(item.children);
      }
    }

    walk(posts);
    return count;
  }

  JsonMap toJson() => <String, Object?>{
        'id': id,
        'slug': slug,
        'categoryId': categoryId,
        'categoryTitle': categoryTitle,
        'title': title,
        'summary': summary,
        'startedAt': startedAt?.toUtc().toIso8601String(),
        'startedBy': startedBy?.toJson(),
        'posts': posts.map((ForumPost item) => item.toJson()).toList(),
        'sourceUrl': sourceUrl,
        'fetchedAt': fetchedAt.toUtc().toIso8601String(),
      };

  static ForumThread fromJson(JsonMap json) => ForumThread(
        id: readInt(json, 'id') ?? 0,
        slug: readString(json, 'slug'),
        categoryId: readInt(json, 'categoryId'),
        categoryTitle: readString(json, 'categoryTitle'),
        title: readString(json, 'title') ?? '',
        summary: readString(json, 'summary') ?? '',
        startedAt: readDateTime(json, 'startedAt'),
        startedBy: _userOrNull(json['startedBy']),
        posts: readObjectList(json, 'posts')
            .map(ForumPost.fromJson)
            .toList(growable: false),
        sourceUrl: readString(json, 'sourceUrl') ?? '',
        fetchedAt: readDateTime(json, 'fetchedAt') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
}

UserReference? _userOrNull(Object? raw) {
  if (raw is Map) return UserReference.fromJson(raw.cast<String, Object?>());
  return null;
}

Map<String, String> _stringMap(Object? raw) {
  if (raw is Map) {
    return raw.map((Object? key, Object? value) => MapEntry('$key', '$value'));
  }
  return const <String, String>{};
}
