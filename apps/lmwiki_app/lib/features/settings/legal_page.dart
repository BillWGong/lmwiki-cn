/// 法律文本阅读页：许可证、第三方声明、隐私政策与 Wiki 内容授权说明。
///
/// 完整文本放在独立阅读页，不在「关于」页面堆叠。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_info.dart';
import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/settings_components.dart';
import '../../navigation/routes.dart';

enum LegalFormat { plain, markdown, contentLicense }

enum LegalDocument {
  appLicense(
    id: 'app-license',
    title: '软件许可证',
    format: LegalFormat.plain,
    asset: 'assets/legal/BPL-1.0.txt',
  ),
  licensing(
    id: 'licensing',
    title: '授权范围说明',
    format: LegalFormat.markdown,
    asset: 'assets/legal/LICENSING.md',
  ),
  thirdParty(
    id: 'third-party',
    title: '第三方许可证',
    format: LegalFormat.markdown,
    asset: 'assets/legal/THIRD_PARTY_NOTICES.md',
  ),
  privacy(
    id: 'privacy',
    title: '隐私政策',
    format: LegalFormat.markdown,
    asset: 'assets/legal/PRIVACY_POLICY.md',
  ),
  contentLicense(
    id: 'content',
    title: 'Wiki 内容授权',
    format: LegalFormat.contentLicense,
    asset: null,
  ),
  historicalGpl(
    id: 'gpl',
    title: 'GPL-3.0（历史版本）',
    format: LegalFormat.plain,
    asset: 'assets/legal/GPL-3.0.txt',
  );

  const LegalDocument({
    required this.id,
    required this.title,
    required this.format,
    required this.asset,
  });

  final String id;
  final String title;
  final LegalFormat format;
  final String? asset;

  static LegalDocument? fromId(String? id) {
    for (final document in values) {
      if (document.id == id) return document;
    }
    return null;
  }
}

class LegalDocumentPage extends StatelessWidget {
  const LegalDocumentPage({super.key, required this.document});

  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    return SettingsScaffold(
      title: document.title,
      fallbackLocation: '/settings/about',
      child: document.format == LegalFormat.contentLicense
          ? const _ContentLicenseBody()
          : _AssetDocumentBody(document: document),
    );
  }
}

class _AssetDocumentBody extends StatelessWidget {
  const _AssetDocumentBody({required this.document});

  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: rootBundle.loadString(document.asset!),
      builder: (BuildContext context, AsyncSnapshot<String> snapshot) {
        if (snapshot.hasError) {
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.page),
            children: const <Widget>[
              SettingsStatusBanner(
                tone: SettingsStatusTone.error,
                message: '无法读取此文档。请更新应用后重试。',
              ),
            ],
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }
        final content = snapshot.data!;
        return SelectionArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.md,
              AppSpacing.page,
              AppSpacing.giant,
            ),
            children: <Widget>[
              if (document == LegalDocument.appLicense)
                const _AppLicenseHeader(),
              if (document == LegalDocument.appLicense)
                const SizedBox(height: AppSpacing.xl),
              if (document == LegalDocument.appLicense)
                _DocumentActions(document: document),
              if (document == LegalDocument.appLicense)
                const SizedBox(height: AppSpacing.xl),
              if (document.format == LegalFormat.plain)
                _PlainLegalText(text: content)
              else
                _MarkdownLegalText(source: content),
              if (document == LegalDocument.licensing) ...<Widget>[
                const SizedBox(height: AppSpacing.xxl),
                _DocumentActions(document: document),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _AppLicenseHeader extends StatelessWidget {
  const _AppLicenseHeader();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: colors.line),
          bottom: BorderSide(color: colors.line),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            AppInfo.applicationLicenseName,
            style: context.text.heading.copyWith(
              fontSize: 20,
              height: 1.3,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'SPDX：${AppInfo.applicationLicenseSpdx} · ${AppInfo.applicationLicenseShort}',
            style: context.text.bodySmall.copyWith(
              fontSize: 13.5,
              color: colors.inkSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            AppInfo.applicationLicenseNote,
            style: context.text.bodySmall.copyWith(
              fontSize: 14,
              height: 1.6,
              color: colors.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _DocumentActions extends StatelessWidget {
  const _DocumentActions({required this.document});

  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    if (document == LegalDocument.appLicense) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          OutlinedButton(
            onPressed: () => context.push(
              AppRoutes.legalDocument(LegalDocument.licensing.id),
            ),
            child: const Text('查看授权范围说明'),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextButton(
            onPressed: () => context.push(
              AppRoutes.legalDocument(LegalDocument.historicalGpl.id),
            ),
            child: const Text('查看历史版本 GPL-3.0 全文'),
          ),
        ],
      );
    }
    if (document == LegalDocument.licensing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          OutlinedButton(
            onPressed: () => context.push(
              AppRoutes.legalDocument(LegalDocument.appLicense.id),
            ),
            child: const Text('查看 BPL-1.0 全文'),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextButton(
            onPressed: () => context.push(
              AppRoutes.legalDocument(LegalDocument.historicalGpl.id),
            ),
            child: const Text('查看历史版本 GPL-3.0 全文'),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }
}

class _PlainLegalText extends StatelessWidget {
  const _PlainLegalText({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return SelectableText(
      text,
      style: context.text.bodySmall.copyWith(
        fontSize: 14.5,
        height: 1.7,
        color: context.colors.ink,
      ),
    );
  }
}

class _ContentLicenseBody extends StatelessWidget {
  const _ContentLicenseBody();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.md,
        AppSpacing.page,
        AppSpacing.giant,
      ),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: colors.line),
              bottom: BorderSide(color: colors.line),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                AppInfo.contentLicense,
                style: context.text.heading.copyWith(
                  fontSize: 21,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '知识共享 署名-相同方式共享 4.0 国际',
                style: context.text.bodySmall.copyWith(
                  fontSize: 13.5,
                  color: colors.inkSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                '词条正文来自「${AppInfo.sourceName}」公开页面，按 ${AppInfo.contentLicense} 授权。'
                '你可以在保留署名与相同许可的前提下复制、改编与再分发正文，'
                '并应注明来源与修改。',
                style: context.text.bodySmall.copyWith(
                  fontSize: 15,
                  height: 1.68,
                  color: colors.ink,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                AppInfo.licenseNote,
                style: context.text.bodySmall.copyWith(
                  fontSize: 13.5,
                  height: 1.55,
                  color: colors.inkSecondary,
                ),
              ),
            ],
          ),
        ),
        SettingsSection(
          title: '范围说明',
          bare: true,
          topSpacing: AppSpacing.xxl,
          children: <Widget>[
            _BulletLine(text: '客户端仅展示词条正文、标题、标签与公开讨论，不改变原站内容的授权。'),
            _BulletLine(text: '图片、音频、视频等媒体不随应用打包，仅按原站地址加载或外链播放，其权利可能另有约定。'),
            _BulletLine(text: '应用界面、图标与程序代码不适用 CC BY-SA 4.0，按「软件许可证」与「第三方许可证」说明处理。'),
            _BulletLine(text: '本应用是非官方第三方客户端，不主张任何官方身份或品牌授权。'),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
        FilledButton(
          onPressed: () =>
              openExternalLink(context, Uri.parse(AppInfo.contentLicenseUrl)),
          child: const Text('查看 CC BY-SA 4.0 许可条款'),
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(
          onPressed: () =>
              openExternalLink(context, Uri.parse(AppInfo.sourceUrl)),
          child: const Text('访问原文站点'),
        ),
      ],
    );
  }
}

class _BulletLine extends StatelessWidget {
  const _BulletLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: colors.accent,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              text,
              style: context.text.bodySmall.copyWith(
                fontSize: 14.5,
                height: 1.6,
                color: colors.inkSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 轻量 Markdown 渲染：标题、列表、提示块、表格与代码块，不引入额外依赖。
class _MarkdownLegalText extends StatelessWidget {
  const _MarkdownLegalText({required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    final blocks = _parseBlocks(source);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final block in blocks) _block(context, block),
      ],
    );
  }

  Widget _block(BuildContext context, _Block block) {
    final colors = context.colors;
    switch (block.kind) {
      case _BlockKind.h1:
        return Padding(
          padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.md),
          child: Text(
            block.text,
            style: context.text.heading.copyWith(
              fontSize: 21,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      case _BlockKind.h2:
        return Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xxl, bottom: AppSpacing.sm),
          child: Text(
            block.text,
            style: context.text.subheading.copyWith(
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      case _BlockKind.h3:
        return Padding(
          padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.xs),
          child: Text(
            block.text,
            style: context.text.bodySmall.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: colors.ink,
            ),
          ),
        );
      case _BlockKind.paragraph:
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Text(
            block.text,
            style: context.text.bodySmall.copyWith(
              fontSize: 14.5,
              height: 1.68,
              color: colors.inkSecondary,
            ),
          ),
        );
      case _BlockKind.bullet:
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 8, left: AppSpacing.xs),
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: colors.inkTertiary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  block.text,
                  style: context.text.bodySmall.copyWith(
                    fontSize: 14.5,
                    height: 1.6,
                    color: colors.inkSecondary,
                  ),
                ),
              ),
            ],
          ),
        );
      case _BlockKind.quote:
        return Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.md),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: colors.surfaceAlt,
            borderRadius: AppRadius.borderM,
            border: Border(left: BorderSide(color: colors.accent, width: 2)),
          ),
          child: Text(
            block.text,
            style: context.text.caption.copyWith(
              fontSize: 13.5,
              height: 1.55,
              color: colors.inkSecondary,
            ),
          ),
        );
      case _BlockKind.code:
        return Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.md),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: colors.surfaceAlt,
            borderRadius: AppRadius.borderM,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              block.text,
              style: context.text.bodySmall.copyWith(
                fontSize: 13,
                height: 1.5,
                color: colors.ink,
              ),
            ),
          ),
        );
      case _BlockKind.table:
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.lg),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: _LegalTable(rows: block.rows),
          ),
        );
      case _BlockKind.rule:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Divider(height: 1, color: colors.line),
        );
    }
  }
}

class _LegalTable extends StatelessWidget {
  const _LegalTable({required this.rows});

  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (rows.isEmpty) return const SizedBox.shrink();
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: colors.line),
        borderRadius: AppRadius.borderM,
      ),
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: TableBorder(
          horizontalInside: BorderSide(color: colors.line),
          verticalInside: BorderSide(color: colors.line),
        ),
        children: <TableRow>[
          for (var r = 0; r < rows.length; r++)
            TableRow(
              decoration: r == 0
                  ? BoxDecoration(color: colors.surfaceAlt)
                  : const BoxDecoration(),
              children: <Widget>[
                for (final cell in rows[r])
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 240),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      child: Text(
                        cell,
                        style: context.text.caption.copyWith(
                          fontSize: 12.5,
                          height: 1.45,
                          fontWeight: r == 0
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: r == 0 ? colors.ink : colors.inkSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

enum _BlockKind { h1, h2, h3, paragraph, bullet, quote, code, table, rule }

class _Block {
  _Block(
    this.kind, {
    this.text = '',
    this.rows = const <List<String>>[],
  });

  final _BlockKind kind;
  final String text;
  final List<List<String>> rows;
}

String _cleanInline(String raw) {
  var text = raw.trim();
  // 链接 [文字](地址) 只保留文字，避免法律文本中出现不可点击的原始 Markdown。
  text = text.replaceAllMapped(
    RegExp(r'\[([^\]]+)\]\([^)]*\)'),
    (Match match) => match.group(1) ?? '',
  );
  text = text.replaceAll('**', '').replaceAll('`', '');
  return text;
}

bool _startsMarkdownBlock(String rawLine) {
  final trimmed = rawLine.trim();
  if (trimmed.isEmpty) return true;
  if (trimmed.startsWith('```') ||
      trimmed.startsWith('|') ||
      trimmed.startsWith('#') ||
      trimmed.startsWith('> ') ||
      trimmed.startsWith('- ') ||
      trimmed.startsWith('* ') ||
      RegExp(r'^\d+\.\s').hasMatch(trimmed) ||
      RegExp(r'^-{3,}$').hasMatch(trimmed)) {
    return true;
  }
  return false;
}

List<_Block> _parseBlocks(String source) {
  final lines = source.replaceAll('\r\n', '\n').split('\n');
  final blocks = <_Block>[];
  final paragraph = <String>[];
  var i = 0;

  void flushParagraph() {
    if (paragraph.isEmpty) return;
    blocks.add(_Block(_BlockKind.paragraph, text: _cleanInline(paragraph.join(' '))));
    paragraph.clear();
  }

  while (i < lines.length) {
    final line = lines[i];
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      flushParagraph();
      i += 1;
      continue;
    }
    if (trimmed.startsWith('```')) {
      flushParagraph();
      final code = <String>[];
      i += 1;
      while (i < lines.length && !lines[i].trim().startsWith('```')) {
        code.add(lines[i]);
        i += 1;
      }
      i += 1;
      blocks.add(_Block(_BlockKind.code, text: code.join('\n')));
      continue;
    }
    if (trimmed.startsWith('|') && trimmed.endsWith('|')) {
      flushParagraph();
      final rows = <List<String>>[];
      while (i < lines.length) {
        final rowLine = lines[i].trim();
        if (!rowLine.startsWith('|') || !rowLine.endsWith('|')) break;
        final cells = rowLine
            .substring(1, rowLine.length - 1)
            .split('|')
            .map(_cleanInline)
            .toList(growable: false);
        final isSeparator = cells.every(
          (String cell) => RegExp(r'^:?-{2,}:?$').hasMatch(cell),
        );
        if (!isSeparator) rows.add(cells);
        i += 1;
      }
      blocks.add(_Block(_BlockKind.table, rows: rows));
      continue;
    }
    if (RegExp(r'^-{3,}$').hasMatch(trimmed)) {
      flushParagraph();
      blocks.add(_Block(_BlockKind.rule));
      i += 1;
      continue;
    }
    if (trimmed.startsWith('### ')) {
      flushParagraph();
      blocks.add(_Block(_BlockKind.h3, text: _cleanInline(trimmed.substring(4))));
      i += 1;
      continue;
    }
    if (trimmed.startsWith('## ')) {
      flushParagraph();
      blocks.add(_Block(_BlockKind.h2, text: _cleanInline(trimmed.substring(3))));
      i += 1;
      continue;
    }
    if (trimmed.startsWith('# ')) {
      flushParagraph();
      blocks.add(_Block(_BlockKind.h1, text: _cleanInline(trimmed.substring(2))));
      i += 1;
      continue;
    }
    if (trimmed.startsWith('> ')) {
      flushParagraph();
      final quote = <String>[];
      while (i < lines.length && lines[i].trim().startsWith('> ')) {
        quote.add(lines[i].trim().substring(2));
        i += 1;
      }
      blocks.add(_Block(_BlockKind.quote, text: _cleanInline(quote.join(' '))));
      continue;
    }
    if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
      flushParagraph();
      final item = <String>[trimmed.substring(2)];
      i += 1;
      while (i < lines.length) {
        final next = lines[i];
        final nextTrimmed = next.trim();
        if (nextTrimmed.isEmpty || _startsMarkdownBlock(next)) break;
        item.add(nextTrimmed);
        i += 1;
      }
      blocks.add(_Block(_BlockKind.bullet, text: _cleanInline(item.join(' '))));
      continue;
    }
    if (RegExp(r'^\d+\.\s').hasMatch(trimmed)) {
      flushParagraph();
      final item = <String>[trimmed];
      i += 1;
      while (i < lines.length) {
        final next = lines[i];
        final nextTrimmed = next.trim();
        if (nextTrimmed.isEmpty || _startsMarkdownBlock(next)) break;
        item.add(nextTrimmed);
        i += 1;
      }
      blocks.add(_Block(_BlockKind.paragraph, text: _cleanInline(item.join(' '))));
      continue;
    }
    paragraph.add(trimmed);
    i += 1;
  }
  flushParagraph();
  return blocks;
}
