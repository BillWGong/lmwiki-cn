/// P2-05：黄金样本质量指标。
///
/// 目标（`docs/RENDERER_SPEC.md` 2.1）：召回 ≥0.995、精确 ≥0.99、结构 =1.00、
/// 脚注 100%、链接 100%、未支持块 0。
library;

import 'dart:convert';
import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

import 'golden_support.dart';
import 'metrics.dart';

void main() {
  final manifest = readJsonFile('test/fixtures/manifest.json');
  final articles = (manifest['articles']! as List<Object?>)
      .cast<Map<String, Object?>>()
      .where((Map<String, Object?> entry) => entry['restricted'] != true)
      .toList(growable: false);
  final knownPaths = loadKnownPaths('test/fixtures/sitemap_paths.txt');
  final pythonReport =
      readJsonFile('test/fixtures/python_quality_metrics.json');
  final pythonRows = <String, Map<String, Object?>>{
    for (final row in (pythonReport['rows']! as List<Object?>)
        .cast<Map<String, Object?>>())
      row['slug']! as String: row,
  };

  final results = <ArticleMetrics>[];

  group('质量指标（7 篇公开样本）', () {
    for (final entry in articles) {
      final slug = entry['slug']! as String;
      final name = slug.replaceAll('/', '');
      test(name, () {
        final html = File('test/fixtures/articles/$name.content.html')
            .readAsStringSync();
        final document = const ArticleHtmlParser().parseFragment(
          html,
          url: Uri.parse(entry['url']! as String),
          meta: PageMeta(
            title: entry['title'] as String?,
            tags: (entry['tags']! as List<Object?>).cast<String>(),
            revision: entry['revision'] as int?,
          ),
        );
        final metrics = computeMetrics(
          slug: slug,
          fixtureHtml: html,
          document: document,
          knownPaths: knownPaths,
        );
        results.add(metrics);

        expect(metrics.recall, greaterThanOrEqualTo(0.995),
            reason: '$name 召回率');
        expect(metrics.precision, greaterThanOrEqualTo(0.99),
            reason: '$name 精确率');
        expect(metrics.duplication8, lessThanOrEqualTo(0.25),
            reason: '$name 8-gram 重复率');
        expect(metrics.structureFidelity, 1.0,
            reason: '$name 结构保真度：${metrics.structure}');
        expect(metrics.footnoteOk, isTrue, reason: '$name 脚注双向匹配');
        expect(metrics.unsupported, 0, reason: '$name 存在未支持块');
        expect(
          metrics.linksResolvable,
          metrics.linksInternal,
          reason:
              '$name 站内链接可解析率 ${metrics.linksResolvable}/${metrics.linksInternal}',
        );

        final python = pythonRows[slug]!;
        // 允许 Dart 略优于/略差于 Python（参考实现非 Oracle），但差距必须可解释且很小。
        final pythonRecall = (python['recall_3gram']! as num).toDouble();
        final pythonPrecision = (python['precision_3gram']! as num).toDouble();
        expect(
          metrics.recall,
          greaterThanOrEqualTo(pythonRecall - 0.001),
          reason: '$name Dart 召回 ${metrics.recall} 明显低于 Python $pythonRecall',
        );
        expect(
          metrics.precision,
          greaterThanOrEqualTo(pythonPrecision - 0.001),
          reason:
              '$name Dart 精确 ${metrics.precision} 明显低于 Python $pythonPrecision',
        );
      });
    }
  });

  tearDownAll(() {
    if (results.isEmpty) return;
    final summary = <String, Object?>{
      'articles': results.length,
      'recall_3gram_min': results
          .map((ArticleMetrics item) => item.recall)
          .reduce((double a, double b) => a < b ? a : b),
      'precision_3gram_min': results
          .map((ArticleMetrics item) => item.precision)
          .reduce((double a, double b) => a < b ? a : b),
      'duplication_8gram_max': results
          .map((ArticleMetrics item) => item.duplication8)
          .reduce((double a, double b) => a > b ? a : b),
      'structure_fidelity_min': results
          .map((ArticleMetrics item) => item.structureFidelity)
          .reduce((double a, double b) => a < b ? a : b),
      'footnote_all_ok':
          results.every((ArticleMetrics item) => item.footnoteOk),
      'unsupported_total': results.fold<int>(
          0, (int sum, ArticleMetrics item) => sum + item.unsupported),
      'links_resolvable_ratio': results.fold<int>(
              0, (int sum, ArticleMetrics item) => sum + item.linksResolvable) /
          results.fold<int>(
              0, (int sum, ArticleMetrics item) => sum + item.linksInternal),
      'rows': results
          .map((ArticleMetrics item) => item.toJson())
          .toList(growable: false),
    };
    final output = File('build/reports/quality_metrics_dart.json');
    output.parent.createSync(recursive: true);
    output
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(summary));
  });
}
