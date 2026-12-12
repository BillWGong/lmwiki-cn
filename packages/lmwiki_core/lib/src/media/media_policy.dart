/// 词条媒体（图片）地址策略（`docs/adr/0017`、`docs/CONTENT_POLICY.md` 1.2）。
///
/// 只回答两个问题：
/// 1. 上游写入的图片地址能否规范化成一个可请求的 HTTPS 地址；
/// 2. 该地址是否属于原站附件域名，即「允许在应用内直接展示」。
///
/// 这里不做任何网络请求，也不决定是否离线保存。正文与附件授权是两件事：
/// 词条正文为 CC BY-SA 4.0，附件授权未确认，因此客户端只做**按需展示**，
/// 不转存为应用资源、不打包、不做批量预取，也不在本期做离线持久化。
library;

/// 图片地址解析与白名单。
abstract final class MediaPolicy {
  /// 原站附件 CDN 与主站（部分图片直接从主站重定向）。
  static const Set<String> _fileHosts = <String>{
    'lostmedia.wdfiles.com',
    'lostmedia.wikidot.com',
    'www.lostmedia.wikidot.com',
  };

  /// Wikidot 官方头像接口（Phase 5 用户资料使用，正文暂不请求）。
  static const Set<String> _avatarHosts = <String>{'www.wikidot.com'};

  static const Set<String> _filePrefixes = <String>{
    '/local--files/',
    '/local--resized-images/',
  };

  /// 规范化图片地址：相对路径、协议相对、`http:` 都按原站地址补齐。
  ///
  /// 返回 null 表示不可展示（空值、可执行协议、非白名单主机）。
  static Uri? resolve(String raw, {Uri? base}) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    final lowered = value.toLowerCase();
    for (final blocked in const <String>[
      'javascript:',
      'data:',
      'file:',
      'blob:',
      'about:',
    ]) {
      if (lowered.startsWith(blocked)) return null;
    }

    var candidate = value;
    if (candidate.startsWith('//')) {
      candidate = 'https:$candidate';
    }
    var uri = Uri.tryParse(candidate);
    if (uri == null) return null;

    if (!uri.hasScheme) {
      // 上游写成 `local--files/x/a.png` 这类相对路径时，以词条地址为基准。
      if (base == null) return null;
      uri = base.resolve(candidate);
    }
    // wdfiles 与主站都支持 HTTPS；明文 HTTP 一律升级，不保留明文通道。
    if (uri.scheme == 'http') {
      uri = uri.replace(scheme: 'https');
    }
    if (uri.scheme != 'https') return null;
    if (!isAllowed(uri)) return null;
    return uri;
  }

  /// 地址是否属于允许展示的原站媒体。
  static bool isAllowed(Uri uri) {
    if (uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    if (_avatarHosts.contains(host)) {
      return uri.path == '/avatar.php';
    }
    if (!_fileHosts.contains(host)) return false;
    final path = uri.path.toLowerCase();
    return _filePrefixes.any(path.startsWith);
  }

}

/// 图片门禁的语义类型（与 `ImageGate.kind` 的字符串值对应）。
///
/// 解析阶段按上游 DOM 结构判定，不依赖说明文字的内容匹配；
/// 渲染阶段只按类型决定是否默认折叠。
enum ImageGateKind {
  /// `.image-block-long`：长图折叠。
  long,

  /// `.image-block-warn`：内容警告。
  warning,

  /// 成人内容警告。
  adult,

  /// 血腥内容警告。
  gore,

  /// 惊吓内容警告。
  scary;

  static ImageGateKind fromWire(String? value) {
    for (final kind in values) {
      if (kind.name == value) return kind;
    }
    return ImageGateKind.warning;
  }
}
