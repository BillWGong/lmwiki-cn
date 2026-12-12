/// 正文文档模型：解析器的输出，也是数据库 `article_document` 的持久化单元。
library;

import 'content_block.dart';
import 'entities.dart';
import 'json_support.dart';

/// 当前数据模型版本。破坏性字段变更时递增，并在迁移中处理。
const int articleDocumentSchemaVersion = 1;

/// 解析诊断。未知枚举值、结构异常、未支持组件都记录在这里，而非静默丢弃。
final class ParseDiagnostics {
  ParseDiagnostics({
    Map<String, String> unknownValues = const <String, String>{},
    List<String> warnings = const <String>[],
    Map<String, int> blockCounts = const <String, int>{},
  })  : unknownValues = Map<String, String>.unmodifiable(unknownValues),
        warnings = List<String>.unmodifiable(warnings),
        blockCounts = Map<String, int>.unmodifiable(blockCounts);

  /// 原始字符串 → 降级后的字段名，例如 `{'悬疑': 'contentWarning'}`。
  final Map<String, String> unknownValues;

  /// 解析告警，例如 `footnote_ref_without_definition:3`。
  final List<String> warnings;

  /// 各类块的数量（含嵌套）。
  final Map<String, int> blockCounts;

  JsonMap toJson() => <String, Object?>{
        if (unknownValues.isNotEmpty) 'unknownValues': unknownValues,
        if (warnings.isNotEmpty) 'warnings': warnings,
        if (blockCounts.isNotEmpty) 'blockCounts': blockCounts,
      };

  static ParseDiagnostics fromJson(JsonMap? json) {
    if (json == null) return ParseDiagnostics();
    final unknownRaw = json['unknownValues'];
    final warningsRaw = json['warnings'];
    final countsRaw = json['blockCounts'];
    return ParseDiagnostics(
      unknownValues: unknownRaw is Map
          ? unknownRaw
              .map((Object? key, Object? value) => MapEntry('$key', '$value'))
          : const <String, String>{},
      warnings: warningsRaw is List
          ? warningsRaw.map((Object? item) => '$item').toList()
          : const <String>[],
      blockCounts: countsRaw is Map
          ? countsRaw.map((Object? key, Object? value) =>
              MapEntry('$key', value is num ? value.toInt() : 0))
          : const <String, int>{},
    );
  }
}

/// 文档级来源与授权信息。
final class ArticleSource {
  const ArticleSource({
    required this.fetchedFrom,
    this.license = 'CC BY-SA 4.0',
  });

  final String fetchedFrom;
  final String license;

  JsonMap toJson() =>
      <String, Object?>{'fetchedFrom': fetchedFrom, 'license': license};

  static ArticleSource fromJson(JsonMap json) => ArticleSource(
        fetchedFrom: readString(json, 'fetchedFrom') ?? '',
        license: readString(json, 'license') ?? 'CC BY-SA 4.0',
      );
}

/// 一篇词条的完整正文文档。
///
/// 不变量：
/// - 所有时间均为 UTC；
/// - `blocks` 只包含有类型的 [ContentBlock]；
/// - 受限词条的文档不应存在于数据库（由数据层保证）。
final class ArticleDocument {
  ArticleDocument({
    this.pageId,
    required this.slug,
    required this.url,
    this.title,
    List<String> tags = const <String>[],
    this.revision,
    required List<ContentBlock> blocks,
    List<AttachmentReference> attachments = const <AttachmentReference>[],
    required this.metadata,
    required DateTime fetchedAt,
    required this.contentHash,
    this.plainText,
    this.parserVersion = currentParserVersion,
    this.schemaVersion = articleDocumentSchemaVersion,
    ParseDiagnostics? diagnostics,
    this.source,
  })  : tags = List<String>.unmodifiable(tags),
        blocks = List<ContentBlock>.unmodifiable(blocks),
        attachments = List<AttachmentReference>.unmodifiable(attachments),
        diagnostics = diagnostics ?? ParseDiagnostics(),
        fetchedAt = fetchedAt.toUtc();

  /// 当前解析器版本。升级后按访问顺序懒重解析。
  static const String currentParserVersion = 'dart-1.0.0';

  final int? pageId;
  final String slug;
  final String url;
  final String? title;
  final List<String> tags;
  final int? revision;
  final List<ContentBlock> blocks;
  final List<AttachmentReference> attachments;
  final ArticleMetadata metadata;
  final DateTime fetchedAt;
  final String contentHash;
  final String? plainText;
  final String parserVersion;
  final int schemaVersion;
  final ParseDiagnostics diagnostics;
  final ArticleSource? source;

  /// 词条关联讨论串地址（来自页面 `#discuss-button`）；没有则为空。
  String? get discussionUrl => metadata.discussionUrl;

  /// 站点显示的讨论数；仅用于入口文案，不推断。
  int? get discussionCount => metadata.discussionCount;

  DateTime? get createdAt => metadata.createdAt;
  String? get createdBy => metadata.createdBy;
  DateTime? get lastEditedAt => metadata.lastEditedAt;
  String? get lastEditedBy => metadata.lastEditedBy;
  bool get rewritten => metadata.rewritten;

  int get unsupportedCount => diagnostics.blockCounts['unsupported'] ?? 0;

  /// 深度遍历所有块（含折叠块、Tab、列表子块）。
  Iterable<ContentBlock> get allBlocks sync* {
    Iterable<ContentBlock> walk(List<ContentBlock> blocks) sync* {
      for (final block in blocks) {
        yield block;
        yield* walk(block.children);
      }
    }

    yield* walk(blocks);
  }

  JsonMap toJson() => <String, Object?>{
        'schemaVersion': schemaVersion,
        'parserVersion': parserVersion,
        'pageId': pageId,
        'slug': slug,
        'url': url,
        'title': title,
        'tags': tags,
        'revision': revision,
        'metadata': metadata.toJson(),
        'blocks': blocks
            .map((ContentBlock block) => block.toJson())
            .toList(growable: false),
        'attachments': attachments
            .map((AttachmentReference item) => item.toJson())
            .toList(growable: false),
        'fetchedAt': fetchedAt.toUtc().toIso8601String(),
        'contentHash': contentHash,
        'plainText': plainText,
        'diagnostics': diagnostics.toJson(),
        'source': source?.toJson(),
      };

  static ArticleDocument fromJson(JsonMap json) {
    final schema =
        readInt(json, 'schemaVersion') ?? articleDocumentSchemaVersion;
    if (schema > articleDocumentSchemaVersion) {
      throw JsonFormatException('schemaVersion',
          '文档版本 $schema 高于当前支持的 $articleDocumentSchemaVersion');
    }
    final metadataRaw = json['metadata'];
    final fetchedAt = readDateTime(json, 'fetchedAt') ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final sourceRaw = json['source'];
    return ArticleDocument(
      schemaVersion: schema,
      parserVersion: readString(json, 'parserVersion') ?? 'unknown',
      pageId: readInt(json, 'pageId'),
      slug: readString(json, 'slug') ?? '',
      url: readString(json, 'url') ?? '',
      title: readString(json, 'title'),
      tags: readStringList(json, 'tags'),
      revision: readInt(json, 'revision'),
      metadata: metadataRaw is Map
          ? ArticleMetadata.fromJson(metadataRaw.cast<String, Object?>())
          : ArticleMetadata.empty(),
      blocks: readObjectList(json, 'blocks')
          .map(ContentBlock.fromJson)
          .toList(growable: false),
      attachments: readObjectList(json, 'attachments')
          .map(AttachmentReference.fromJson)
          .toList(growable: false),
      fetchedAt: fetchedAt,
      contentHash: readString(json, 'contentHash') ?? '',
      plainText: readString(json, 'plainText'),
      diagnostics: json['diagnostics'] is Map
          ? ParseDiagnostics.fromJson(
              (json['diagnostics']! as Map).cast<String, Object?>())
          : null,
      source: sourceRaw is Map
          ? ArticleSource.fromJson(sourceRaw.cast<String, Object?>())
          : null,
    );
  }
}
