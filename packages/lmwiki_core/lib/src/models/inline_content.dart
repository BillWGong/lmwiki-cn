/// 行内内容模型。
///
/// 与 `research/reports/parsed/*.json` 的 `inlines` 字段一一对应；
/// Dart 侧使用 camelCase（`footnote_ref` → `footnoteRef`），由 codec 负责映射。
library;

import 'json_support.dart';

/// 行内节点。
sealed class InlineContent {
  const InlineContent();

  String get type;

  JsonMap toJson();

  static InlineContent fromJson(JsonMap json) {
    final type = requireString(json, 'type');
    switch (type) {
      case 'text':
        return TextInline(
          text: requireString(json, 'text'),
          marks: readStringList(json, 'marks'),
        );
      case 'link':
        return LinkInline(
          href: readString(json, 'href') ?? '',
          text: readString(json, 'text') ?? '',
          internal: readBoolOrFalse(json, 'internal'),
          marks: readStringList(json, 'marks'),
        );
      case 'image':
        return ImageInline(
          src: readString(json, 'src') ?? '',
          alt: readString(json, 'alt') ?? '',
        );
      case 'user':
        return UserInline(
          name: readString(json, 'name') ?? '',
          profileUrl: readString(json, 'profileUrl'),
          avatarUrl: readString(json, 'avatarUrl'),
          userId: readInt(json, 'userId'),
        );
      case 'footnoteRef':
        return FootnoteRefInline(index: requireInt(json, 'index'));
      default:
        throw JsonFormatException('type', '未知行内类型：$type');
    }
  }
}

/// 纯文本，可带行内标记（`bold` `italic` `code` `sup` `sub` `color:#hex` `size:…`）。
final class TextInline extends InlineContent {
  const TextInline({required this.text, this.marks = const <String>[]});

  final String text;
  final List<String> marks;

  @override
  String get type => 'text';

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'text': text,
        'marks': marks,
      };
}

/// 链接。`internal` 表示站内链接（以 `/` 开头或指向主站域名）。
final class LinkInline extends InlineContent {
  const LinkInline({
    required this.href,
    required this.text,
    required this.internal,
    this.marks = const <String>[],
  });

  final String href;
  final String text;
  final bool internal;
  final List<String> marks;

  @override
  String get type => 'link';

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'href': href,
        'text': text,
        'internal': internal,
        'marks': marks,
      };
}

/// 行内图片。
final class ImageInline extends InlineContent {
  const ImageInline({required this.src, required this.alt});

  final String src;
  final String alt;

  @override
  String get type => 'image';

  @override
  JsonMap toJson() => <String, Object?>{'type': type, 'src': src, 'alt': alt};
}

/// 用户名（来自 `span.printuser`）。
///
/// `profileUrl` / `avatarUrl` 直接来自页面 DOM；缺失时用户名不可点击，
/// 不按用户名拼接地址（`USER_PROFILE_SPEC` 2.1）。
final class UserInline extends InlineContent {
  const UserInline({
    required this.name,
    this.profileUrl,
    this.avatarUrl,
    this.userId,
  });

  final String name;
  final String? profileUrl;
  final String? avatarUrl;
  final int? userId;

  bool get hasProfileLink =>
      profileUrl != null && profileUrl!.trim().isNotEmpty;

  @override
  String get type => 'user';

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'name': name,
        if (profileUrl != null) 'profileUrl': profileUrl,
        if (avatarUrl != null) 'avatarUrl': avatarUrl,
        if (userId != null) 'userId': userId,
      };
}

/// 脚注引用。
final class FootnoteRefInline extends InlineContent {
  const FootnoteRefInline({required this.index});

  /// 与 `footnote-N` 中的 N 对应。
  final int index;

  @override
  String get type => 'footnoteRef';

  @override
  JsonMap toJson() => <String, Object?>{'type': type, 'index': index};
}
