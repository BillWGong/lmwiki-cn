/// DOM 辅助函数。
///
/// `package:html` 与 BeautifulSoup 的文本语义不同（前者 `text` 直接拼接、不插入分隔符），
/// 这里显式实现与 Python 参考实现一致的 `get_text(separator, strip)` 行为，
/// 并统一跳过 `<script>`/`<style>`/`<noscript>`，避免把脚本内容当正文。
library;

import 'package:html/dom.dart';

/// 站点注入的非正文节点（`docs/RENDERER_SPEC.md` 第 1 节）。
const Set<String> chromeClasses = <String>{
  'pagestyle-container',
  'tags-tool',
  'copy-box',
  'comments-box',
  'anchor',
  'top-info',
  'radius-div',
};

const Set<String> _nonContentTags = <String>{'script', 'style', 'noscript'};

bool isNonContentTag(String name) => _nonContentTags.contains(name);

/// 按文档顺序遍历元素后代。
Iterable<Element> descendants(Node root) sync* {
  for (final node in root.nodes) {
    if (node is Element) {
      yield node;
      yield* descendants(node);
    }
  }
}

/// 第一个满足条件的后代元素（不含自身）。
Element? firstDescendant(Element root, bool Function(Element element) test) {
  for (final element in descendants(root)) {
    if (test(element)) return element;
  }
  return null;
}

bool hasDescendantMatching(Element root, bool Function(Element element) test) =>
    firstDescendant(root, test) != null;

/// 收集文本，语义等价于 BeautifulSoup `get_text(separator, strip=strip)`。
String textOf(
  Node node, {
  String separator = '',
  bool strip = true,
  bool skipNonContent = true,
}) {
  final parts = <String>[];
  void walk(Node current) {
    for (final child in current.nodes) {
      if (child is Text) {
        final raw = child.data;
        final value = strip ? raw.trim() : raw;
        if (value.isNotEmpty) parts.add(value);
      } else if (child is Element) {
        if (skipNonContent && isNonContentTag(child.localName ?? '')) continue;
        walk(child);
      }
    }
  }

  walk(node);
  return parts.join(separator);
}

/// 直接子元素。
List<Element> childElements(Element element) => element.children;

/// 直接子节点中的文本节点。
List<Text> childTexts(Node node) =>
    node.nodes.whereType<Text>().toList(growable: false);

/// CSS 选择器简化：按类名匹配。
bool hasAnyClass(Element element, Set<String> classes) =>
    element.classes.any(classes.contains);

/// 元素是否带有指定 class 之一。
bool hasClass(Element element, String className) =>
    element.classes.contains(className);

/// 第一个带指定 class 的后代。
Element? firstByClass(Element root, String className) => firstDescendant(
    root, (Element element) => element.classes.contains(className));

/// 所有带指定 class 的后代。
List<Element> allByClass(Node root, String className) => descendants(root)
    .where((Element element) => element.classes.contains(className))
    .toList(growable: false);

/// 文档顺序中的下一个元素（先兄弟、再叔伯）。
Element? nextElementInDocument(Element element) {
  Element? current = element;
  while (current != null) {
    final sibling = current.nextElementSibling;
    if (sibling != null) return sibling;
    final parent = current.parent;
    if (parent == null) return null;
    current = parent;
  }
  return null;
}

/// 找到元素之后（文档顺序）的第一个 `<p>`，用于嵌入块标题的回退提取。
///
/// 与 BeautifulSoup `find_all_next` 一致：文档顺序包含元素自身的后代，
/// 因此空的 `<p><iframe></iframe></p>` 会先于后续图注被命中。
Element? followingParagraph(Element element) {
  final inner = firstDescendant(
      element, (Element candidate) => candidate.localName == 'p');
  if (inner != null) return inner;

  Element? current = element;
  while (current != null) {
    var sibling = current.nextElementSibling;
    while (sibling != null) {
      if (sibling.localName == 'p') return sibling;
      final nested = firstDescendant(
          sibling, (Element candidate) => candidate.localName == 'p');
      if (nested != null) return nested;
      sibling = sibling.nextElementSibling;
    }
    current = current.parent;
  }
  return null;
}

/// 折叠空白为单个空格（不 trim），与 Python `re.sub(r'\s+', ' ', text)` 一致。
String collapseWhitespace(String input) =>
    input.replaceAll(RegExp(r'\s+'), ' ');
