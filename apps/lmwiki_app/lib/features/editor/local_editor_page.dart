/// 本地 Wikitext 编辑（Phase 5.1）。
///
/// 不依赖 Wikidot API/授权：手动输入或粘贴源码、本地编辑、草稿恢复、
/// 行级差异与安全预览。**没有发布按钮**，正式保存仍在官方网页完成。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../bootstrap/app_providers.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_top_bar.dart';
import '../../design_system/components/foundation.dart';
import '../../design_system/components/segmented_tabs.dart';
import 'local_draft_store.dart';

class LocalEditorPage extends ConsumerStatefulWidget {
  const LocalEditorPage({super.key, required this.slug, required this.title});

  final String slug;
  final String title;

  @override
  ConsumerState<LocalEditorPage> createState() => _LocalEditorPageState();
}

class _LocalEditorPageState extends ConsumerState<LocalEditorPage> {
  late final _WikitextController _controller;
  late final LocalDraftStore _store;
  String _baseline = '';
  bool _dirty = false;
  DateTime? _savedAt;
  Timer? _autosave;
  int _mode = 0;

  @override
  void initState() {
    super.initState();
    _store = ref.read(localDraftStoreProvider);
    _controller = _WikitextController()..addListener(_onChanged);
    final draft = _store.load(widget.slug);
    _controller.text = draft?.source ?? '';
    _baseline = draft?.source ?? '';
    _savedAt = draft?.savedAt;
  }

  void _onChanged() {
    if (!_dirty) setState(() => _dirty = true);
    _autosave?.cancel();
    _autosave = Timer(const Duration(seconds: 2), _save);
  }

  void _save() {
    final now = DateTime.now().toUtc();
    _store.save(
      LocalDraft(
        slug: widget.slug,
        title: widget.title,
        source: _controller.text,
        savedAt: now,
      ),
    );
    if (!mounted) return;
    setState(() {
      _savedAt = now;
      _dirty = false;
    });
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('删除本地草稿'),
        content: const Text('只会删除本机保存的草稿，不影响 Wiki 上的内容。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _store.delete(widget.slug);
    if (!mounted) return;
    setState(() {
      _controller.text = '';
      _baseline = '';
      _savedAt = null;
      _dirty = false;
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('本地草稿已删除')));
  }

  void _setBaseline() {
    setState(() => _baseline = _controller.text);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已把当前内容设为差异对比基线')));
  }

  @override
  void dispose() {
    _autosave?.cancel();
    // 退出时直接落盘，不再触发 setState（此时 widget 正在销毁）。
    _store.save(
      LocalDraft(
        slug: widget.slug,
        title: widget.title,
        source: _controller.text,
        savedAt: DateTime.now().toUtc(),
      ),
    );
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title.isEmpty ? '本地草稿' : widget.title;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            AppTopBar(
              title: '本地编辑',
              onBack: () => Navigator.of(context).maybePop(),
              actions: <Widget>[
                IconButton(
                  tooltip: '保存草稿',
                  icon: const Icon(Icons.save_outlined),
                  onPressed: _save,
                ),
                PopupMenuButton<String>(
                  tooltip: '更多',
                  icon: const Icon(Icons.more_horiz, size: 22),
                  onSelected: (String value) {
                    if (value == 'baseline') _setBaseline();
                    if (value == 'delete') unawaited(_delete());
                  },
                  itemBuilder: (BuildContext context) =>
                      const <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'baseline',
                          child: Text('设当前内容为对比基线'),
                        ),
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Text('删除本地草稿'),
                        ),
                      ],
                ),
              ],
            ),
            Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.xs,
              AppSpacing.page,
              AppSpacing.xs,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    style: context.text.caption.copyWith(
                      color: context.colors.inkSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  _statusLabel(),
                  style: context.text.micro.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (_mode) {
              1 => _PreviewView(source: _controller.text),
              2 => _DiffView(baseline: _baseline, current: _controller.text),
              _ => _EditorView(controller: _controller),
            },
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.xs,
                AppSpacing.page,
                AppSpacing.xs,
              ),
              child: Column(
                children: <Widget>[
                  AppSegmentedTabs<int>(
                    values: const <int>[0, 1, 2],
                    labels: const <String>['编辑', '预览', '差异'],
                    selected: _mode,
                    onChanged: (int value) => setState(() => _mode = value),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '草稿只保存在本机；正式发布请在官方网页完成。',
                      style: context.text.caption.copyWith(
                        color: context.colors.inkTertiary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ],
        ),
      ),
    );
  }

  String _statusLabel() {
    if (_dirty) return '未保存';
    if (_savedAt == null) return '新草稿';
    final local = _savedAt!.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '已保存 $hour:$minute';
  }
}

class _EditorView extends StatelessWidget {
  const _EditorView({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      maxLines: null,
      expands: true,
      textAlignVertical: TextAlignVertical.top,
      keyboardType: TextInputType.multiline,
      style: context.text.mono.copyWith(
        fontSize: 14,
        height: 1.55,
        color: context.colors.ink,
      ),
      decoration: const InputDecoration(
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: EdgeInsets.all(AppSpacing.page),
        hintText: '在此输入或粘贴 Wikidot 源码…',
      ),
    );
  }
}

/// 轻量语法高亮：按行识别标题/列表/引用，再处理常见行内标记。
class _WikitextController extends TextEditingController {
  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (withComposing) return TextSpan(style: style, text: text);
    final colors = context.colors;
    final base = style ?? DefaultTextStyle.of(context).style;
    final spans = <InlineSpan>[];
    final lines = text.split('\n');
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      final lineStyle = _lineStyle(line, base, colors);
      spans.add(
        TextSpan(style: lineStyle, children: _inline(line, lineStyle, colors)),
      );
      if (index != lines.length - 1) spans.add(const TextSpan(text: '\n'));
    }
    return TextSpan(style: base, children: spans);
  }

  static TextStyle _lineStyle(String line, TextStyle base, AppColors colors) {
    if (RegExp(r'^\++\s').hasMatch(line)) {
      return base.copyWith(color: colors.accent, fontWeight: FontWeight.w600);
    }
    if (RegExp(r'^\s*>').hasMatch(line)) {
      return base.copyWith(
        color: colors.inkSecondary,
        fontStyle: FontStyle.italic,
      );
    }
    if (RegExp(r'^\s*[-]{4,}\s*$').hasMatch(line)) {
      return base.copyWith(color: colors.inkTertiary);
    }
    if (RegExp(r'^\s*[*#]+\s').hasMatch(line)) {
      return base.copyWith(color: colors.inkSecondary);
    }
    return base.copyWith(color: colors.ink);
  }

  static List<InlineSpan> _inline(
    String line,
    TextStyle base,
    AppColors colors,
  ) {
    final pattern = RegExp(
      r'(\*\*.+?\*\*|//.+?//|@@.+?@@|\[\[.+?\]\]|\[https?://\S+ .+?\]|##.+?##)',
    );
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in pattern.allMatches(line)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: line.substring(cursor, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: base.copyWith(fontWeight: FontWeight.w600),
          ),
        );
      } else if (token.startsWith('//')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: base.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else if (token.startsWith('@@')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: base.copyWith(
              backgroundColor: colors.surfaceAlt,
              color: colors.inkSecondary,
            ),
          ),
        );
      } else if (token.startsWith('[[')) {
        spans.add(
          TextSpan(
            text: token,
            style: base.copyWith(color: colors.accent),
          ),
        );
      } else if (token.startsWith('[')) {
        spans.add(
          TextSpan(
            text: token,
            style: base.copyWith(color: colors.accent),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: token,
            style: base.copyWith(color: colors.warning),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < line.length) {
      spans.add(TextSpan(text: line.substring(cursor)));
    }
    return spans;
  }
}

/// 安全的本地预览：只支持标题、列表、引用、分隔线、粗斜体/代码/链接。
class _PreviewView extends StatelessWidget {
  const _PreviewView({required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    final blocks = _parsePreview(source);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.lg,
        AppSpacing.page,
        AppSpacing.huge,
      ),
      children: <Widget>[
        Text(
          '本地预览 · 与站点最终渲染可能不同',
          style: context.text.micro.copyWith(color: context.colors.inkTertiary),
        ),
        const SizedBox(height: AppSpacing.md),
        for (final block in blocks) block.toWidget(context),
      ],
    );
  }

  static List<_PreviewBlock> _parsePreview(String source) {
    final blocks = <_PreviewBlock>[];
    final paragraph = <String>[];
    var inCode = false;
    final code = <String>[];

    void flush() {
      if (paragraph.isEmpty) return;
      blocks.add(
        _PreviewBlock(text: paragraph.join(' '), kind: _PreviewKind.body),
      );
      paragraph.clear();
    }

    for (final line in source.split('\n')) {
      if (line.trim() == '[[code]]' || line.trim() == '[[/code]]') {
        if (inCode) {
          blocks.add(
            _PreviewBlock(text: code.join('\n'), kind: _PreviewKind.code),
          );
          code.clear();
        } else {
          flush();
        }
        inCode = !inCode;
        continue;
      }
      if (inCode) {
        code.add(line);
        continue;
      }
      final heading = RegExp(r'^(\++)\s+(.*)$').firstMatch(line);
      if (heading != null) {
        flush();
        blocks.add(
          _PreviewBlock(
            text: heading.group(2)!.trim(),
            kind: _PreviewKind.heading,
            level: heading.group(1)!.length,
          ),
        );
        continue;
      }
      if (RegExp(r'^\s*[-]{4,}\s*$').hasMatch(line)) {
        flush();
        blocks.add(const _PreviewBlock(text: '', kind: _PreviewKind.divider));
        continue;
      }
      if (RegExp(r'^\s*[*#]+\s').hasMatch(line)) {
        flush();
        blocks.add(
          _PreviewBlock(
            text: line.replaceFirst(RegExp(r'^\s*[*#]+\s+'), ''),
            kind: _PreviewKind.bullet,
          ),
        );
        continue;
      }
      if (RegExp(r'^\s*>').hasMatch(line)) {
        flush();
        blocks.add(
          _PreviewBlock(
            text: line.replaceFirst(RegExp(r'^\s*>\s?'), ''),
            kind: _PreviewKind.quote,
          ),
        );
        continue;
      }
      if (line.trim().isEmpty) {
        flush();
        continue;
      }
      paragraph.add(line.trim());
    }
    flush();
    if (inCode && code.isNotEmpty) {
      blocks.add(_PreviewBlock(text: code.join('\n'), kind: _PreviewKind.code));
    }
    return blocks;
  }
}

enum _PreviewKind { heading, body, bullet, quote, code, divider }

class _PreviewBlock {
  const _PreviewBlock({required this.text, required this.kind, this.level = 2});

  final String text;
  final _PreviewKind kind;
  final int level;

  Widget toWidget(BuildContext context) {
    switch (kind) {
      case _PreviewKind.divider:
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          child: Hairline(),
        );
      case _PreviewKind.heading:
        final style = switch (level) {
          1 => context.text.display,
          2 => context.text.heading,
          3 => context.text.subheading,
          _ => context.text.bodySmall.copyWith(fontWeight: FontWeight.w600),
        };
        return Padding(
          padding: const EdgeInsets.only(
            top: AppSpacing.lg,
            bottom: AppSpacing.sm,
          ),
          child: Text.rich(_inlineSpan(text, style, context)),
        );
      case _PreviewKind.bullet:
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('·', style: context.text.bodySmall),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text.rich(
                  _inlineSpan(text, context.text.bodySmall, context),
                ),
              ),
            ],
          ),
        );
      case _PreviewKind.quote:
        return Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
          padding: const EdgeInsets.only(left: AppSpacing.md),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: context.colors.line, width: 2),
            ),
          ),
          child: Text.rich(
            _inlineSpan(
              text,
              context.text.bodySmall.copyWith(
                color: context.colors.inkSecondary,
              ),
              context,
            ),
          ),
        );
      case _PreviewKind.code:
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: AppSpacing.md),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: context.colors.surfaceAlt,
            borderRadius: AppRadius.borderS,
          ),
          child: Text(
            text,
            style: context.text.mono.copyWith(
              fontSize: 13,
              color: context.colors.inkSecondary,
            ),
          ),
        );
      case _PreviewKind.body:
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Text.rich(_inlineSpan(text, context.text.bodySmall, context)),
        );
    }
  }

  static TextSpan _inlineSpan(
    String text,
    TextStyle style,
    BuildContext context,
  ) {
    final colors = context.colors;
    final pattern = RegExp(
      r'(\*\*.+?\*\*|//.+?//|@@.+?@@|\[\[.+?\]\]|\[https?://\S+ .+?\])',
    );
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: style.copyWith(fontWeight: FontWeight.w600),
          ),
        );
      } else if (token.startsWith('//')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: style.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else if (token.startsWith('@@')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: style.copyWith(
              backgroundColor: colors.surfaceAlt,
              fontFamily: 'SF Mono',
            ),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: token,
            style: style.copyWith(color: colors.accent),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < text.length) spans.add(TextSpan(text: text.substring(cursor)));
    return TextSpan(style: style, children: spans);
  }
}

/// 行级差异（LCS）。只用于本地草稿对比，不代表站点版本历史。
class _DiffView extends StatelessWidget {
  const _DiffView({required this.baseline, required this.current});

  final String baseline;
  final String current;

  @override
  Widget build(BuildContext context) {
    final rows = _diff(baseline.split('\n'), current.split('\n'));
    final colors = context.colors;
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      itemCount: rows.length + 1,
      itemBuilder: (BuildContext context, int index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.sm,
              AppSpacing.page,
              AppSpacing.sm,
            ),
            child: Text(
              '与打开时/当前基线的行级差异；不代表站点历史版本。',
              style: context.text.micro.copyWith(color: colors.inkTertiary),
            ),
          );
        }
        final row = rows[index - 1];
        final background = switch (row.kind) {
          _DiffKind.added => colors.success.withAlpha(20),
          _DiffKind.removed => colors.danger.withAlpha(20),
          _DiffKind.same => null,
        };
        final prefix = switch (row.kind) {
          _DiffKind.added => '+',
          _DiffKind.removed => '-',
          _DiffKind.same => ' ',
        };
        return Container(
          color: background,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.page,
            vertical: 1,
          ),
          child: Text(
            '$prefix ${row.text}',
            style: context.text.mono.copyWith(
              fontSize: 13,
              height: 1.5,
              color: colors.inkSecondary,
            ),
          ),
        );
      },
    );
  }

  static List<_DiffLine> _diff(List<String> a, List<String> b) {
    // 超大文本退化为逐行替换，避免 O(n*m) 卡住界面。
    if (a.length > 1200 || b.length > 1200) {
      return <_DiffLine>[
        for (final line in a) _DiffLine(text: line, kind: _DiffKind.removed),
        for (final line in b) _DiffLine(text: line, kind: _DiffKind.added),
      ];
    }
    final table = List<List<int>>.generate(
      a.length + 1,
      (_) => List<int>.filled(b.length + 1, 0),
    );
    for (var i = a.length - 1; i >= 0; i--) {
      for (var j = b.length - 1; j >= 0; j--) {
        table[i][j] = a[i] == b[j]
            ? table[i + 1][j + 1] + 1
            : (table[i + 1][j] >= table[i][j + 1]
                  ? table[i + 1][j]
                  : table[i][j + 1]);
      }
    }
    final rows = <_DiffLine>[];
    var i = 0;
    var j = 0;
    while (i < a.length && j < b.length) {
      if (a[i] == b[j]) {
        rows.add(_DiffLine(text: a[i], kind: _DiffKind.same));
        i++;
        j++;
      } else if (table[i + 1][j] >= table[i][j + 1]) {
        rows.add(_DiffLine(text: a[i], kind: _DiffKind.removed));
        i++;
      } else {
        rows.add(_DiffLine(text: b[j], kind: _DiffKind.added));
        j++;
      }
    }
    while (i < a.length) {
      rows.add(_DiffLine(text: a[i], kind: _DiffKind.removed));
      i++;
    }
    while (j < b.length) {
      rows.add(_DiffLine(text: b[j], kind: _DiffKind.added));
      j++;
    }
    return rows;
  }
}

enum _DiffKind { same, added, removed }

class _DiffLine {
  const _DiffLine({required this.text, required this.kind});

  final String text;
  final _DiffKind kind;
}
