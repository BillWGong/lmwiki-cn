/// LMWiki CN 数据引擎命令行工具。
///
/// 所有命令都调用正式数据引擎（Repository），不复制解析/同步逻辑；
/// 同样遵守请求预算与内容政策。
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

const String _defaultBaseUrl = 'https://lostmedia.wikidot.com';

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('db',
        abbr: 'd', defaultsTo: '.lmwiki/lmwiki.db', help: 'SQLite 数据库路径')
    ..addOption('base-url', defaultsTo: _defaultBaseUrl, help: '上游站点根地址')
    ..addOption('budget', defaultsTo: '120', help: '每日请求预算（UTC）')
    ..addFlag('offline', negatable: false, help: '禁止任何网络请求')
    ..addFlag('verbose', abbr: 'v', negatable: false, help: '打印脱敏请求日志')
    ..addFlag('incremental', negatable: false, help: 'sync：使用 sitemap 增量同步')
    ..addFlag('force', negatable: false, help: 'sync：忽略 TTL 强制全量索引')
    ..addMultiOption('tag', abbr: 't', help: 'search：标签筛选（可重复）')
    ..addOption('limit', abbr: 'l', defaultsTo: '10', help: 'search：返回条数')
    ..addFlag('json', negatable: false, help: '输出 JSON')
    ..addFlag('help', abbr: 'h', negatable: false, help: '显示帮助');

  ArgResults results;
  try {
    results = parser.parse(arguments);
  } on FormatException catch (error) {
    stderr.writeln('参数错误：${error.message}');
    _usage(parser);
    exit(2);
  }
  if (results['help'] as bool || results.rest.isEmpty) {
    _usage(parser);
    exit(results.rest.isEmpty ? 2 : 0);
  }

  final command = results.rest.first;
  const commands = <String>{'sync', 'search', 'article', 'stats', 'doctor'};
  if (!commands.contains(command)) {
    stderr.writeln('未知命令：$command');
    _usage(parser);
    exit(2);
  }

  final baseUrl = Uri.tryParse(results['base-url'] as String);
  if (baseUrl == null ||
      !allowedHosts.contains(baseUrl.host) ||
      baseUrl.scheme != 'https') {
    stderr.writeln('base-url 必须是 HTTPS 且在白名单内：${allowedHosts.join(', ')}');
    exit(2);
  }
  final budgetLimit = int.tryParse(results['budget'] as String) ?? 0;
  if (budgetLimit <= 0 || budgetLimit > 120) {
    stderr.writeln('budget 必须在 1–120 之间');
    exit(2);
  }
  final offline = results['offline'] as bool;

  final dbFile = File(results['db'] as String);
  dbFile.parent.createSync(recursive: true);
  final database = LmWikiDatabase.open(dbFile.path);
  final budget = RequestBudget(database: database, dailyLimit: budgetLimit);
  final scheduler = RequestScheduler(
    transport: offline ? _OfflineTransport() : IoHttpTransport(),
    budget: budget,
    logger: results['verbose'] as bool
        ? (RequestLogEntry entry) => stderr.writeln(entry)
        : null,
  );
  final sync = SyncCoordinator(
      database: database, scheduler: scheduler, baseUrl: baseUrl);
  final repository = LmWikiRepositoryImpl(
    database: database,
    scheduler: scheduler,
    sync: sync,
    budget: budget,
  );

  var exitCode = 0;
  try {
    switch (command) {
      case 'sync':
        await _sync(repository, results, offline);
      case 'search':
        await _search(repository, results);
      case 'article':
        await _article(repository, results, offline);
      case 'stats':
        _stats(repository, results);
      case 'doctor':
        exitCode = _doctor(repository, results, offline, baseUrl, budgetLimit);
    }
  } on LmWikiError catch (error) {
    stderr.writeln('${error.code}: ${error.message}');
    exitCode = 1;
  } on StateError catch (error) {
    stderr.writeln('错误：${error.message}');
    exitCode = 1;
  } finally {
    repository.close();
  }
  exit(exitCode);
}

void _usage(ArgParser parser) {
  stdout.writeln('LMWiki CN 数据引擎（非官方客户端核心）');
  stdout.writeln('用法：lmwiki <command> [options]');
  stdout.writeln('\n命令：');
  stdout.writeln('  sync      同步轻量索引（默认全量，--incremental 使用 sitemap）');
  stdout.writeln('  search    搜索词条：lmwiki search <关键词> [--tag 标签]');
  stdout.writeln('  article   获取指定词条：lmwiki article <slug> [--offline]');
  stdout.writeln('  stats     本地数据统计');
  stdout.writeln('  doctor    检查数据库、索引、预算与网络配置');
  stdout.writeln('\n参数：');
  stdout.writeln(parser.usage);
}

Future<void> _sync(
    LmWikiRepository repository, ArgResults results, bool offline) async {
  final report = await repository.syncIndex(
    incremental: results['incremental'] as bool,
    offline: offline,
  );
  stdout.writeln(jsonEncode(report.toJson()));
}

Future<void> _search(LmWikiRepository repository, ArgResults results) async {
  final text = results.rest.skip(1).join(' ');
  if (text.trim().isEmpty) {
    stderr.writeln('用法：lmwiki search <关键词>');
    exit(2);
  }
  final limit = int.tryParse(results['limit'] as String) ?? 10;
  final tags = (results['tag'] as List<String>?) ?? const <String>[];
  final search = await repository
      .search(SearchQuery(text: text, tags: tags, limit: limit));
  if (results['json'] as bool) {
    stdout.writeln(jsonEncode(<String, Object?>{
      'query': text,
      'tags': tags,
      'bodyScopeOnly': search.bodyScopeOnly,
      'truncated': search.truncated,
      'indexStale': search.indexStale,
      'indexIndexedAt': search.indexIndexedAt?.toUtc().toIso8601String(),
      'hits': search.hits
          .map((SearchHit hit) => <String, Object?>{
                'slug': hit.slug,
                'title': hit.title,
                'tags': hit.tags,
                'score': hit.score,
                'layer': hit.layer.name,
                'restricted': hit.restricted,
                if (hit.snippet != null) 'snippet': hit.snippet,
              })
          .toList(growable: false),
    }));
    return;
  }
  if (search.hits.isEmpty) {
    stdout.writeln('没有结果');
    return;
  }
  for (final hit in search.hits) {
    stdout.writeln(
        '${hit.score.toStringAsFixed(0).padLeft(4)}  ${hit.title}  [${hit.tags.join(' ')}]  ${hit.slug}');
    if (hit.snippet != null) stdout.writeln('      ${hit.snippet}');
  }
  if (search.bodyScopeOnly) {
    stdout.writeln('（包含已缓存正文命中；正文搜索范围仅限本地缓存）');
  }
}

Future<void> _article(
    LmWikiRepository repository, ArgResults results, bool offline) async {
  if (results.rest.length < 2) {
    stderr.writeln('用法：lmwiki article <slug>');
    exit(2);
  }
  final slug = results.rest[1];
  final view = await repository.openArticle(slug, offline: offline);
  switch (view) {
    case FullArticleView():
      if (results['json'] as bool) {
        stdout.writeln(jsonEncode(<String, Object?>{
          'slug': view.slug,
          'title': view.title,
          'tags': view.tags,
          'cached': view.cached,
          'fetchedAt': view.fetchedAt.toUtc().toIso8601String(),
          'sourceUrl': view.sourceUrl,
          'license': view.license,
          'blocks': view.blocks
              .map((ContentBlock block) => block.toJson())
              .toList(growable: false),
        }));
        return;
      }
      stdout.writeln('# ${view.title}');
      stdout.writeln('标签：${view.tags.join(' ')}');
      stdout.writeln(
          '来源：${view.sourceUrl}（${view.license}）${view.cached ? ' · 缓存' : ''}');
      if (view.notice != null) stdout.writeln('注意：${view.notice}');
      stdout.writeln('');
      _renderBlocks(view.blocks);
    case RestrictedArticleView():
      stdout.writeln('【受限内容】${view.title}');
      stdout.writeln('原因：${view.reasons.join(', ')}');
      stdout.writeln('原文：${view.sourceUrl}');
      stdout.writeln('本客户端不提供该词条正文（V1.0 无解锁通道）。');
    case MissingArticleView():
      stdout.writeln(
          view.degraded ? '暂时无法获取：${view.message}' : '未找到：${view.message}');
  }
}

void _renderBlocks(List<ContentBlock> blocks, {int depth = 0}) {
  final indent = '  ' * depth;
  for (final block in blocks) {
    switch (block) {
      case HeadingBlock():
        stdout.writeln(
            '$indent${'#' * block.level} ${_inlineText(block.inlines)}');
      case ParagraphBlock():
        stdout.writeln('$indent${_inlineText(block.inlines)}');
      case ListBlock():
        for (final item in block.items) {
          stdout.writeln(
              '$indent${block.ordered ? '1.' : '-'} ${_inlineText(item.inlines)}');
          _renderBlocks(item.children, depth: depth + 1);
        }
      case TableBlock():
        for (final row in block.rows) {
          stdout.writeln('$indent| ${row.map(_inlineText).join(' | ')} |');
        }
      case QuoteBlock():
        _renderBlocks(block.blocks, depth: depth + 1);
      case CodeBlock():
        stdout.writeln(
            '$indent```${block.language ?? ''}\n${block.text}\n$indent```');
      case ImageBlock():
        stdout.writeln('$indent[图片] ${block.alt}（${block.src}）');
        if (block.caption.isNotEmpty) {
          stdout.writeln('$indent  ${_inlineText(block.caption)}');
        }
      case GalleryBlock():
        stdout.writeln('$indent[画廊] ${block.images.length} 张');
      case CollapsibleBlock():
        stdout.writeln('$indent[折叠] ${block.label}');
        _renderBlocks(block.blocks, depth: depth + 1);
      case TabViewBlock():
        for (final tab in block.tabs) {
          stdout.writeln('$indent[Tab] ${tab.label}');
          _renderBlocks(tab.blocks, depth: depth + 1);
        }
      case EmbedBlock():
        stdout.writeln('$indent[嵌入/${block.provider}] ${block.title}');
      case FoundRecordBlock():
        for (final row in block.rows) {
          stdout.writeln('$indent${row.values.join(' | ')}');
        }
      case FootnotesBlock():
        stdout.writeln('$indent${block.title}');
        for (final item in block.items) {
          stdout
              .writeln('$indent  [${item.index}] ${_inlineText(item.inlines)}');
        }
      case DividerBlock():
        stdout.writeln('$indent---');
      case UnsupportedBlock():
        stdout.writeln('$indent[未支持元素 ${block.element}] ${block.text}');
    }
  }
}

String _inlineText(List<InlineContent> inlines) {
  final buffer = StringBuffer();
  for (final inline in inlines) {
    switch (inline) {
      case TextInline():
        buffer.write(inline.text);
      case LinkInline():
        buffer.write(inline.text);
      case UserInline():
        buffer.write(inline.name);
      case FootnoteRefInline():
        buffer.write('[${inline.index}]');
      case ImageInline():
        buffer.write('[图片:${inline.alt}]');
    }
  }
  return buffer.toString();
}

void _stats(LmWikiRepository repository, ArgResults results) {
  final stats = repository.stats();
  if (results['json'] as bool) {
    stdout.writeln(jsonEncode(stats));
    return;
  }
  stdout.writeln('词条：${stats['articles']}（正文缓存 ${stats['documents']}）');
  stdout.writeln('状态：${stats['byState']}');
  stdout.writeln('分级：${stats['byTier']}');
  stdout.writeln('收藏：${stats['bookmarks']} · 历史：${stats['history']}');
  stdout.writeln('数据库：${stats['sizeBytes']} 字节');
  stdout.writeln(
      '预算：${stats['budgetUsed']}/${stats['budgetLimit']}（UTC ${stats['budgetDay']}）');
}

int _doctor(
  LmWikiRepository repository,
  ArgResults results,
  bool offline,
  Uri baseUrl,
  int budgetLimit,
) {
  final stats = repository.stats();
  final fts =
      stats['ftsTables'] as Map<String, Object?>? ?? const <String, Object?>{};
  final checks = <String, Object?>{
    'schemaVersion': stats['schemaVersion'],
    'integrity': stats['integrity'],
    'fts5': fts,
    'articles': stats['articles'],
    'documents': stats['documents'],
    'budget': '${stats['budgetUsed']}/$budgetLimit',
    'budgetDay': stats['budgetDay'],
    'offline': offline,
    'baseUrl': baseUrl.toString(),
    'allowedHost': allowedHosts.contains(baseUrl.host),
  };
  final healthy = stats['integrity'] == 'ok' &&
      fts.values.every((Object? value) => value == true) &&
      (stats['schemaVersion'] as int? ?? 0) == schemaVersion;
  checks['healthy'] = healthy;
  if (results['json'] as bool) {
    stdout.writeln(jsonEncode(checks));
  } else {
    stdout.writeln(
        'schema=${checks['schemaVersion']} integrity=${checks['integrity']} fts5=$fts');
    stdout.writeln(
        '词条=${checks['articles']} 正文=${checks['documents']} 预算=${checks['budget']}');
    stdout.writeln('网络=${offline ? 'offline' : baseUrl}');
    stdout.writeln(healthy ? '状态：正常' : '状态：异常');
  }
  return healthy ? 0 : 1;
}

/// 离线传输：任何请求都立即失败，避免离线命令产生流量。
class _OfflineTransport implements HttpTransport {
  @override
  Future<HttpResponseData> send(HttpRequestSpec spec,
      {CancelToken? cancelToken}) async {
    throw const NetworkUnavailableError(message: '离线模式');
  }

  @override
  void close() {}
}
