/// 黄金样本回归：Dart 解析器输出与 Python 参考输出结构一致。
library;

import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

import 'golden_support.dart';

void main() {
  final manifest = readJsonFile('test/fixtures/manifest.json');
  final articles = (manifest['articles']! as List<Object?>)
      .cast<Map<String, Object?>>()
      .where((Map<String, Object?> entry) => entry['restricted'] != true)
      .toList(growable: false);

  group('黄金样本结构一致（7 篇公开词条）', () {
    for (final entry in articles) {
      final slug = entry['slug']! as String;
      final name = slug.replaceAll('/', '');
      test(name, () {
        final url = Uri.parse(entry['url']! as String);
        final html = File('test/fixtures/articles/$name.content.html')
            .readAsStringSync();
        final reference =
            readJsonFile('test/fixtures/python_parsed/$name.json');
        // 夹具只保留 #page-content，创建/编辑信息在站点外壳中，
        // 因此这几项由同一批次的 Python 参考输出提供。
        DateTime? time(Object? raw) {
          final iso = referenceTimeToIso(raw);
          return iso == null ? null : DateTime.parse(iso);
        }

        final meta = PageMeta(
          title: entry['title'] as String?,
          tags: (entry['tags']! as List<Object?>).cast<String>(),
          revision: entry['revision'] as int?,
          createdAt: time(reference['created_at']),
          createdBy: reference['creator'] as String?,
          lastEditedAt: time(reference['last_edited']),
          lastEditedBy: reference['last_editor'] as String?,
          rewritten: reference['rewritten'] == true,
        );
        final document =
            const ArticleHtmlParser().parseFragment(html, url: url, meta: meta);
        final expected = <String, Object?>{
          'slug': reference['slug'],
          'url': reference['url'],
          'title': reference['title'],
          'tags': reference['tags'],
          'revision': reference['revision'],
          'createdAt': referenceTimeToIso(reference['created_at']),
          'creator': reference['creator'],
          'lastEdited': referenceTimeToIso(reference['last_edited']),
          'lastEditor': reference['last_editor'],
          'rewritten': reference['rewritten'],
          'blocks': reference['blocks'],
        };
        final normalizedExpected = normalizeReference(expected);
        final normalizedActual = normalizeDart(documentProjection(document));
        final reconciled = reconcileKnownDeviations(
            slug, normalizedExpected, normalizedActual);
        final difference = firstDifference(
          normalizeInlineWhitespace(
              mergeAdjacentParagraphs(reconciled.expected)),
          normalizeInlineWhitespace(mergeAdjacentParagraphs(reconciled.actual)),
        );
        expect(
          difference,
          isNull,
          reason:
              '$name 与 Python 参考输出不一致：$difference；已解释差异：${reconciled.deviations}',
        );
        if (slug == '/phigros') {
          expect(reconciled.deviations,
              contains('python_live_iteration_dropped_heading:相关图片'));
        }
      });
    }
  });

  test('脚本与非白名单嵌入不会进入文档', () {
    final html = File('test/fixtures/articles/thecreepyeye-gif.content.html')
        .readAsStringSync();
    final document = const ArticleHtmlParser().parseFragment(
      html,
      url: Uri.parse('https://lostmedia.wikidot.com/thecreepyeye-gif'),
      meta:
          const PageMeta(title: 'thecreepyeye-gif', tags: <String>['视频', '发现']),
    );
    final serialized = document.toJson().toString();
    expect(serialized.contains('<script'), isFalse);
    expect(serialized.contains('javascript:'), isFalse);
    expect(document.diagnostics.blockCounts['unsupported'] ?? 0, 0);
  });
}
