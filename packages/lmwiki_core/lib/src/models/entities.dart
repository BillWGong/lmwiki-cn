/// 词条索引、用户数据与同步元信息的领域实体。
///
/// 与 `docs/DATA_MODEL.md` 第 3 节一一对应；数据库行由 `database/` 层映射到这些对象。
library;

import 'community.dart';
import 'enums.dart';
import 'json_support.dart';

/// 页面元信息（来自 `.top-info` 与 `#page-info`）。
final class ArticleMetadata {
  ArticleMetadata({
    DateTime? createdAt,
    this.createdBy,
    this.createdByRef,
    DateTime? lastEditedAt,
    this.lastEditedBy,
    this.lastEditedByRef,
    this.rewritten = false,
    this.discussionUrl,
    this.discussionCount,
    Map<String, String> provenance = const <String, String>{},
  })  : createdAt = createdAt?.toUtc(),
        lastEditedAt = lastEditedAt?.toUtc(),
        provenance = Map<String, String>.unmodifiable(provenance);

  factory ArticleMetadata.empty() => ArticleMetadata();

  final DateTime? createdAt;
  final String? createdBy;

  /// 创建者身份引用（头像与主页入口）；页面未输出 `.printuser` 时为空。
  final UserReference? createdByRef;
  final DateTime? lastEditedAt;
  final String? lastEditedBy;
  final UserReference? lastEditedByRef;
  final bool rewritten;

  /// 词条关联讨论串（来自页面 `#discuss-button`）；随元信息一起持久化。
  final String? discussionUrl;
  final int? discussionCount;

  /// 字段 → 来源：`top_info` / `page_info` / `sitemap` / `inferred`。
  final Map<String, String> provenance;

  ArticleMetadata copyWith({
    DateTime? createdAt,
    String? createdBy,
    UserReference? createdByRef,
    DateTime? lastEditedAt,
    String? lastEditedBy,
    UserReference? lastEditedByRef,
    bool? rewritten,
    String? discussionUrl,
    int? discussionCount,
    Map<String, String>? provenance,
  }) =>
      ArticleMetadata(
        createdAt: createdAt ?? this.createdAt,
        createdBy: createdBy ?? this.createdBy,
        createdByRef: createdByRef ?? this.createdByRef,
        lastEditedAt: lastEditedAt ?? this.lastEditedAt,
        lastEditedBy: lastEditedBy ?? this.lastEditedBy,
        lastEditedByRef: lastEditedByRef ?? this.lastEditedByRef,
        rewritten: rewritten ?? this.rewritten,
        discussionUrl: discussionUrl ?? this.discussionUrl,
        discussionCount: discussionCount ?? this.discussionCount,
        provenance: provenance ?? this.provenance,
      );

  JsonMap toJson() => <String, Object?>{
        'createdAt': createdAt?.toUtc().toIso8601String(),
        'createdBy': createdBy,
        'createdByRef': createdByRef?.toJson(),
        'lastEditedAt': lastEditedAt?.toUtc().toIso8601String(),
        'lastEditedBy': lastEditedBy,
        'lastEditedByRef': lastEditedByRef?.toJson(),
        'rewritten': rewritten,
        'discussionUrl': discussionUrl,
        'discussionCount': discussionCount,
        'provenance': provenance,
      };

  static ArticleMetadata fromJson(JsonMap json) => ArticleMetadata(
        createdAt: readDateTime(json, 'createdAt'),
        createdBy: readString(json, 'createdBy'),
        createdByRef: _userOrNull(json['createdByRef']),
        lastEditedAt: readDateTime(json, 'lastEditedAt'),
        lastEditedBy: readString(json, 'lastEditedBy'),
        lastEditedByRef: _userOrNull(json['lastEditedByRef']),
        rewritten: readBoolOrFalse(json, 'rewritten'),
        discussionUrl: readString(json, 'discussionUrl'),
        discussionCount: readInt(json, 'discussionCount'),
        provenance: _stringMap(json['provenance']),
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

/// 修订信息。V1.0 只拥有当前版本，`historyAvailable` 恒为 false。
final class RevisionMetadata {
  const RevisionMetadata({
    required this.revision,
    required this.observedAt,
    required this.source,
    this.historyAvailable = false,
  });

  final int? revision;
  final DateTime observedAt;
  final String source;
  final bool historyAvailable;

  JsonMap toJson() => <String, Object?>{
        'revision': revision,
        'observedAt': observedAt.toUtc().toIso8601String(),
        'source': source,
        'historyAvailable': historyAvailable,
      };

  static RevisionMetadata fromJson(JsonMap json) => RevisionMetadata(
        revision: readInt(json, 'revision'),
        observedAt: readDateTime(json, 'observedAt') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        source: readString(json, 'source') ?? 'unknown',
        historyAvailable: readBoolOrFalse(json, 'historyAvailable'),
      );
}

/// 附件引用。`licenseStatus != confirmed` 时只允许外链。
final class AttachmentReference {
  const AttachmentReference({
    required this.id,
    this.pageId,
    required this.url,
    required this.kind,
    this.caption,
    this.license,
    this.licenseStatus = LicenseStatus.unknown,
    required this.firstSeenAt,
  });

  final String id;
  final int? pageId;
  final String url;
  final AttachmentKind kind;
  final String? caption;
  final String? license;
  final LicenseStatus licenseStatus;
  final DateTime firstSeenAt;

  /// 是否允许本地缓存 / 再分发。
  bool get cacheable => licenseStatus == LicenseStatus.confirmed;

  JsonMap toJson() => <String, Object?>{
        'id': id,
        'pageId': pageId,
        'url': url,
        'kind': kind.wire,
        'caption': caption,
        'license': license,
        'licenseStatus': licenseStatus.wire,
        'firstSeenAt': firstSeenAt.toUtc().toIso8601String(),
      };

  static AttachmentReference fromJson(JsonMap json) => AttachmentReference(
        id: readString(json, 'id') ?? '',
        pageId: readInt(json, 'pageId'),
        url: readString(json, 'url') ?? '',
        kind: decodeEnumOrDefault(readString(json, 'kind'),
            AttachmentKind.byWire, AttachmentKind.unknown),
        caption: readString(json, 'caption'),
        license: readString(json, 'license'),
        licenseStatus: decodeEnumOrDefault(readString(json, 'licenseStatus'),
            LicenseStatus.byWire, LicenseStatus.unknown),
        firstSeenAt: readDateTime(json, 'firstSeenAt') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
}

/// 标签字典项。
final class TagRecord {
  const TagRecord({
    required this.tag,
    required this.kind,
    required this.firstSeenAt,
    this.pageCount = 0,
  });

  final String tag;
  final TagKind kind;
  final DateTime firstSeenAt;
  final int pageCount;

  JsonMap toJson() => <String, Object?>{
        'tag': tag,
        'kind': kind.wire,
        'firstSeenAt': firstSeenAt.toUtc().toIso8601String(),
        'pageCount': pageCount,
      };
}

/// 内容分级结果。
final class ContentRestriction {
  const ContentRestriction({
    required this.articleId,
    required this.tier,
    required this.reasons,
    required this.decidedAt,
    required this.decidedBy,
  });

  final int articleId;
  final ContentTier tier;

  /// `['adult']` / `['gore']` / `['unknownTag:悬疑']` / `['missing_tags']`。
  final List<String> reasons;
  final DateTime decidedAt;

  /// `tag_rule` / `default_unknown` / `manual`。
  final String decidedBy;

  bool get isBlocked => tier.isBlocked;

  JsonMap toJson() => <String, Object?>{
        'articleId': articleId,
        'tier': tier.wire,
        'reasons': reasons,
        'decidedAt': decidedAt.toUtc().toIso8601String(),
        'decidedBy': decidedBy,
      };
}

/// 词条索引条目。
final class ArticleIndexEntry {
  ArticleIndexEntry({
    this.id,
    this.pageId,
    this.identitySource = IdentitySource.slug,
    required this.slug,
    required this.title,
    String? titleNorm,
    required List<String> tags,
    this.primaryStatus = MediaStatus.unknown,
    this.sourceStatus = SourceStatus.unknown,
    this.existenceStatus = ExistenceStatus.unknown,
    this.mediaType = MediaType.unknown,
    this.tier = ContentTier.unknown,
    this.state = ArticleState.active,
    DateTime? lastModifiedHint,
    this.missCount = 0,
    required DateTime indexedAt,
    required DateTime lastSeenInIndex,
  })  : titleNorm = titleNorm ?? normalizeTitle(title),
        tags = List<String>.unmodifiable(tags),
        lastModifiedHint = lastModifiedHint?.toUtc(),
        indexedAt = indexedAt.toUtc(),
        lastSeenInIndex = lastSeenInIndex.toUtc();

  /// 本地自增主键；入库前为 null。
  final int? id;

  /// 上游稳定 ID，唯一可空；首次打开详情后回填。
  final int? pageId;
  final IdentitySource identitySource;

  /// 当前路径（含前导 `/`），唯一且可变。
  final String slug;
  final String title;

  /// 归一化标题：去首尾空白、全角转半角、拉丁字母小写、内部空白折叠。
  final String titleNorm;

  /// 上游原始标签。
  final List<String> tags;

  final MediaStatus primaryStatus;
  final SourceStatus sourceStatus;
  final ExistenceStatus existenceStatus;
  final MediaType mediaType;
  final ContentTier tier;
  final ArticleState state;

  /// sitemap lastmod 的冗余副本，供增量 diff 免 join。
  final DateTime? lastModifiedHint;

  /// 连续未在 `/all:all` 中出现的次数。
  final int missCount;

  final DateTime indexedAt;
  final DateTime lastSeenInIndex;

  ArticleIndexEntry copyWith({
    int? id,
    int? pageId,
    IdentitySource? identitySource,
    String? slug,
    String? title,
    String? titleNorm,
    List<String>? tags,
    MediaStatus? primaryStatus,
    SourceStatus? sourceStatus,
    ExistenceStatus? existenceStatus,
    MediaType? mediaType,
    ContentTier? tier,
    ArticleState? state,
    DateTime? lastModifiedHint,
    int? missCount,
    DateTime? indexedAt,
    DateTime? lastSeenInIndex,
  }) =>
      ArticleIndexEntry(
        id: id ?? this.id,
        pageId: pageId ?? this.pageId,
        identitySource: identitySource ?? this.identitySource,
        slug: slug ?? this.slug,
        title: title ?? this.title,
        titleNorm: titleNorm ?? this.titleNorm,
        tags: tags ?? this.tags,
        primaryStatus: primaryStatus ?? this.primaryStatus,
        sourceStatus: sourceStatus ?? this.sourceStatus,
        existenceStatus: existenceStatus ?? this.existenceStatus,
        mediaType: mediaType ?? this.mediaType,
        tier: tier ?? this.tier,
        state: state ?? this.state,
        lastModifiedHint: lastModifiedHint ?? this.lastModifiedHint,
        missCount: missCount ?? this.missCount,
        indexedAt: indexedAt ?? this.indexedAt,
        lastSeenInIndex: lastSeenInIndex ?? this.lastSeenInIndex,
      );

  JsonMap toJson() => <String, Object?>{
        'id': id,
        'pageId': pageId,
        'identitySource': identitySource.wire,
        'slug': slug,
        'title': title,
        'titleNorm': titleNorm,
        'tags': tags,
        'primaryStatus': primaryStatus.wire,
        'sourceStatus': sourceStatus.wire,
        'existenceStatus': existenceStatus.wire,
        'mediaType': mediaType.wire,
        'tier': tier.wire,
        'state': state.wire,
        'lastModifiedHint': lastModifiedHint?.toUtc().toIso8601String(),
        'missCount': missCount,
        'indexedAt': indexedAt.toUtc().toIso8601String(),
        'lastSeenInIndex': lastSeenInIndex.toUtc().toIso8601String(),
      };

  static ArticleIndexEntry fromJson(JsonMap json) => ArticleIndexEntry(
        id: readInt(json, 'id'),
        pageId: readInt(json, 'pageId'),
        identitySource: decodeEnumOrDefault(readString(json, 'identitySource'),
            IdentitySource.byWire, IdentitySource.slug),
        slug: readString(json, 'slug') ?? '',
        title: readString(json, 'title') ?? '',
        titleNorm: readString(json, 'titleNorm'),
        tags: readStringList(json, 'tags'),
        primaryStatus: decodeEnumOrDefault(readString(json, 'primaryStatus'),
            MediaStatus.byWire, MediaStatus.unknown),
        sourceStatus: decodeEnumOrDefault(readString(json, 'sourceStatus'),
            SourceStatus.byWire, SourceStatus.unknown),
        existenceStatus: decodeEnumOrDefault(
            readString(json, 'existenceStatus'),
            ExistenceStatus.byWire,
            ExistenceStatus.unknown),
        mediaType: decodeEnumOrDefault(
            readString(json, 'mediaType'), MediaType.byWire, MediaType.unknown),
        tier: decodeEnumOrDefault(
            readString(json, 'tier'), ContentTier.byWire, ContentTier.unknown),
        state: decodeEnumOrDefault(readString(json, 'state'),
            ArticleState.byWire, ArticleState.active),
        lastModifiedHint: readDateTime(json, 'lastModifiedHint'),
        missCount: readInt(json, 'missCount') ?? 0,
        indexedAt: readDateTime(json, 'indexedAt') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        lastSeenInIndex: readDateTime(json, 'lastSeenInIndex') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
}

/// 标题归一化：全角转半角、小写、折叠空白。
String normalizeTitle(String input) {
  final buffer = StringBuffer();
  bool lastWasSpace = false;
  for (final rune in input.runes) {
    var code = rune;
    // 全角 ASCII（U+FF01–U+FF5E）转半角
    if (code >= 0xFF01 && code <= 0xFF5E) {
      code -= 0xFEE0;
    } else if (code == 0x3000) {
      code = 0x20;
    }
    final char = String.fromCharCode(code);
    final isSpace = char.trim().isEmpty;
    if (isSpace) {
      if (!lastWasSpace && buffer.isNotEmpty) {
        buffer.write(' ');
        lastWasSpace = true;
      }
    } else {
      buffer.write(char.toLowerCase());
      lastWasSpace = false;
    }
  }
  return buffer.toString().trim();
}

/// 收藏。不因正文清理、归档或 404 删除。
final class Bookmark {
  const Bookmark({
    required this.articleId,
    required this.slugAtSave,
    required this.titleAtSave,
    this.note,
    required this.createdAt,
    this.archivedAt,
  });

  final int articleId;
  final String slugAtSave;
  final String titleAtSave;
  final String? note;
  final DateTime createdAt;
  final DateTime? archivedAt;

  JsonMap toJson() => <String, Object?>{
        'articleId': articleId,
        'slugAtSave': slugAtSave,
        'titleAtSave': titleAtSave,
        'note': note,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'archivedAt': archivedAt?.toUtc().toIso8601String(),
      };
}

/// 阅读历史。
final class ReadingHistoryEntry {
  const ReadingHistoryEntry({
    required this.articleId,
    required this.lastReadAt,
    this.readCount = 1,
    this.scrollProgress,
    this.excluded = false,
  });

  final int articleId;
  final DateTime lastReadAt;
  final int readCount;
  final double? scrollProgress;

  /// 受限内容不计入历史。
  final bool excluded;

  JsonMap toJson() => <String, Object?>{
        'articleId': articleId,
        'lastReadAt': lastReadAt.toUtc().toIso8601String(),
        'readCount': readCount,
        'scrollProgress': scrollProgress,
        'excluded': excluded,
      };
}

/// 标签订阅（V1.0 只影响动态筛选，不推送）。
final class Subscription {
  const Subscription({
    required this.id,
    this.kind = 'tag',
    required this.value,
    required this.createdAt,
  });

  final String id;
  final String kind;
  final String value;
  final DateTime createdAt;

  JsonMap toJson() => <String, Object?>{
        'id': id,
        'kind': kind,
        'value': value,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };
}

/// slug 别名（来自 RecentChanges 的 R 事件或随包别名表）。
final class SlugAlias {
  const SlugAlias({
    required this.oldSlug,
    required this.newSlug,
    required this.observedAt,
    this.expiresAt,
  });

  final String oldSlug;
  final String newSlug;
  final DateTime observedAt;
  final DateTime? expiresAt;

  JsonMap toJson() => <String, Object?>{
        'oldSlug': oldSlug,
        'newSlug': newSlug,
        'observedAt': observedAt.toUtc().toIso8601String(),
        'expiresAt': expiresAt?.toUtc().toIso8601String(),
      };
}

/// 身份合并审计记录。
final class MergeLogEntry {
  const MergeLogEntry({
    this.id,
    required this.fromArticleId,
    required this.intoArticleId,
    this.pageId,
    required this.reason,
    required this.mergedAt,
  });

  final int? id;
  final int fromArticleId;
  final int intoArticleId;
  final int? pageId;
  final String reason;
  final DateTime mergedAt;

  JsonMap toJson() => <String, Object?>{
        'id': id,
        'fromArticleId': fromArticleId,
        'intoArticleId': intoArticleId,
        'pageId': pageId,
        'reason': reason,
        'mergedAt': mergedAt.toUtc().toIso8601String(),
      };
}
