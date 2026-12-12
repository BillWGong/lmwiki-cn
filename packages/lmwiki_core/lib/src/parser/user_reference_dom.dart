/// 从 Wikidot 的 `span.printuser` 提取用户引用。
///
/// 词条署名、正文用户提及、论坛帖子作者与成员列表共用同一套规则：
/// - 用户名取带文字的 `a[href*="/user:info/"]`，保留原始大小写；
/// - 主页地址只接受 `www.wikidot.com/user:info/*`，不按用户名拼接；
/// - 头像只接受官方 `avatar.php`（由 `MediaPolicy` 校验）；
/// - 用户数字 ID 只从头像查询参数或 `userInfo(id)` 读取，不推测。
library;

import 'package:html/dom.dart';

import '../community/community_urls.dart';
import '../media/media_policy.dart';
import '../models/community.dart';
import 'html_dom.dart';

/// 解析一个 `.printuser` 元素；无法得到用户名时返回 null。
UserReference? userReferenceFromElement(
  Element span, {
  required String source,
  Uri? baseUrl,
}) {
  Element? textAnchor;
  for (final anchor in span.querySelectorAll("a[href*='/user:info/']")) {
    if (textOf(anchor).isNotEmpty) {
      textAnchor = anchor;
      break;
    }
  }

  final name = (textAnchor == null ? textOf(span) : textOf(textAnchor)).trim();
  if (name.isEmpty) return null;

  final rawHref = textAnchor?.attributes['href'];
  final profile = rawHref == null
      ? null
      : CommunityUrls.resolveProfile(rawHref, base: baseUrl);

  final avatar = span.querySelector("img[src*='avatar.php']");
  final rawAvatar = avatar?.attributes['src'];
  final avatarUri =
      rawAvatar == null ? null : MediaPolicy.resolve(rawAvatar, base: baseUrl);

  return UserReference(
    name: name,
    userId: _userIdOf(span, avatar),
    profileUrl: profile?.toString(),
    avatarUrl: avatarUri?.toString(),
    avatarKind:
        avatarUri == null ? UserAvatarKind.missing : UserAvatarKind.unknown,
    source: source,
  );
}

int? _userIdOf(Element span, Element? avatar) {
  final raw = avatar?.attributes['src'];
  if (raw != null) {
    final uri = Uri.tryParse(raw);
    final id = int.tryParse(uri?.queryParameters['userid'] ?? '');
    if (id != null) return id;
  }
  final onclick = span.querySelector('a')?.attributes['onclick'] ?? '';
  final match = RegExp(r'userInfo\((\d+)\)').firstMatch(onclick);
  return match == null ? null : int.tryParse(match.group(1)!);
}
