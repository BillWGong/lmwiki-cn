/// 官方媒体嵌入策略（`docs/adr/0018`、`docs/MEDIA_COMPATIBILITY.md`）。
///
/// 只做三件事：
/// 1. 把上游 iframe 地址规范化为可校验的 HTTPS 地址；
/// 2. 从地址中提取平台视频 ID 与分 P；
/// 3. 生成「原视频页面」地址，供不嵌入或加载失败时使用。
///
/// 不解析直链、不请求播放地址、不绕过平台的登录或地区限制。
library;

/// 解析后的嵌入信息。
final class ResolvedEmbed {
  const ResolvedEmbed({
    required this.provider,
    required this.mediaType,
    required this.embedUrl,
    required this.canonicalUrl,
    required this.videoId,
    required this.page,
    required this.availability,
  });

  final String provider;
  final String mediaType;

  /// 可直接放进受控播放器的官方播放器地址（HTTPS）。
  final Uri? embedUrl;

  /// 原视频页面（HTTPS），用于外部打开。
  final Uri? canonicalUrl;

  /// 平台视频 ID：B 站为 BV 号或 `av123`。
  final String? videoId;

  /// 分 P，从 1 开始。
  final int? page;

  /// `available` / `linkOnly` / `unsupported`。
  final String availability;

  bool get canEmbed => availability == 'available' && embedUrl != null;
  bool get canOpenSource => canonicalUrl != null;
}

/// 受支持的官方播放器与视频页面。
abstract final class EmbedPolicy {
  /// 官方站外播放器主机。
  static const Set<String> playerHosts = <String>{'player.bilibili.com'};

  /// 官方播放器在移动端会自动跳转到这个页面（`player.html` 内联脚本）。
  static const String mobilePlayerHost = 'www.bilibili.com';
  static const String mobilePlayerPath = '/blackboard/';

  /// 原视频页面主机（外部浏览器打开，应用内不加载）。
  static const Set<String> videoPageHosts = <String>{
    'www.bilibili.com',
    'm.bilibili.com',
  };

  static final RegExp _bvid = RegExp(r'^BV[0-9A-Za-z]{10}$');
  static final RegExp _aid = RegExp(r'^av(\d+)$', caseSensitive: false);

  /// 规范化 iframe 的 `src`：协议相对、相对路径、缺失 scheme 都补成 HTTPS。
  static Uri? resolve(String raw, {Uri? base}) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    final lowered = value.toLowerCase();
    if (lowered.startsWith('javascript:') ||
        lowered.startsWith('data:') ||
        lowered.startsWith('file:') ||
        lowered.startsWith('blob:')) {
      return null;
    }
    var candidate = value;
    if (candidate.startsWith('//')) candidate = 'https:$candidate';
    var uri = Uri.tryParse(candidate);
    if (uri == null) return null;
    if (!uri.hasScheme) {
      if (base == null) return null;
      uri = base.resolve(candidate);
    }
    if (uri.scheme == 'http') uri = uri.replace(scheme: 'https');
    if (uri.scheme != 'https') return null;
    return uri;
  }

  /// 识别受支持的官方播放器地址，并补齐必要参数。
  ///
  /// 只接受 `player.bilibili.com/player.html`；其余主机一律不嵌入。
  static ResolvedEmbed resolveEmbed(String raw, {Uri? base}) {
    final uri = resolve(raw, base: base);
    if (uri == null) {
      return const ResolvedEmbed(
        provider: 'unknown',
        mediaType: 'other',
        embedUrl: null,
        canonicalUrl: null,
        videoId: null,
        page: null,
        availability: 'unsupported',
      );
    }
    if (uri.host == 'player.bilibili.com' && uri.path == '/player.html') {
      return _bilibili(uri);
    }
    if (videoPageHosts.contains(uri.host) && uri.path.startsWith('/video/')) {
      // 直接给了原视频页：可以安全外链，但不内嵌。
      final id = _videoIdFrom(uri.pathSegments.lastOrNull);
      return ResolvedEmbed(
        provider: 'bilibili',
        mediaType: 'video',
        embedUrl: null,
        canonicalUrl: _canonical(id, null),
        videoId: id,
        page: null,
        availability: 'linkOnly',
      );
    }
    return ResolvedEmbed(
      provider: 'unknown',
      mediaType: 'other',
      embedUrl: null,
      canonicalUrl: uri,
      videoId: null,
      page: null,
      availability: 'unsupported',
    );
  }

  static ResolvedEmbed _bilibili(Uri uri) {
    final query = uri.queryParameters;
    final bvid = _validBvid(query['bvid']);
    final aid = _validAid(query['aid']);
    final videoId = bvid ?? aid;
    final page = int.tryParse(query['p'] ?? query['page'] ?? '1') ?? 1;
    if (videoId == null) {
      return const ResolvedEmbed(
        provider: 'bilibili',
        mediaType: 'video',
        embedUrl: null,
        canonicalUrl: null,
        videoId: null,
        page: null,
        availability: 'linkOnly',
      );
    }
    final embedQuery = <String, String>{
      if (bvid != null) 'bvid': bvid,
      if (aid != null) 'aid': aid.replaceFirst(RegExp('^av'), ''),
      'p': '$page',
      // 应用内不允许自动播放。
      'autoplay': '0',
      if (query['muted'] != null) 'muted': query['muted']!,
      if (query['danmaku'] != null) 'danmaku': query['danmaku']!,
      'high_quality': query['high_quality'] ?? '1',
      if (query['poster'] != null) 'poster': query['poster']!,
      if (query['t'] != null) 't': query['t']!,
    };
    final embedUrl = Uri(
      scheme: 'https',
      host: 'player.bilibili.com',
      path: '/player.html',
      queryParameters: embedQuery,
    );
    return ResolvedEmbed(
      provider: 'bilibili',
      mediaType: 'video',
      embedUrl: embedUrl,
      canonicalUrl: _canonical(videoId, page),
      videoId: videoId,
      page: page,
      availability: 'available',
    );
  }

  static String? _validBvid(String? raw) {
    final value = raw?.trim();
    if (value == null || !_bvid.hasMatch(value)) return null;
    return value;
  }

  static String? _validAid(String? raw) {
    final value = raw?.trim();
    if (value == null || value.isEmpty) return null;
    final withPrefix = value.toLowerCase().startsWith('av') ? value : 'av$value';
    return _aid.hasMatch(withPrefix) ? withPrefix.toLowerCase() : null;
  }

  static String? _videoIdFrom(String? raw) {
    if (raw == null) return null;
    return _validBvid(raw) ?? _validAid(raw);
  }

  /// 原视频页面；分 P 大于 1 时带上 `p`。
  static Uri? _canonical(String? videoId, int? page) {
    if (videoId == null) return null;
    final query = page != null && page > 1 ? '?p=$page' : '';
    return Uri.parse('https://www.bilibili.com/video/$videoId$query');
  }

  /// 播放器地址是否仍在允许范围内（WebView 导航校验）。
  ///
  /// 移动端 UA 下，官方 `player.html` 会自行跳转到
  /// `www.bilibili.com/blackboard/webplayer/mbplayer.html`；
  /// 这是同一个官方播放器，必须允许，否则会在应用内白屏。
  static bool isAllowedPlayerNavigation(Uri uri) {
    if (uri.scheme != 'https') return false;
    if (playerHosts.contains(uri.host)) return true;
    return uri.host == mobilePlayerHost &&
        uri.path.startsWith(mobilePlayerPath);
  }
}
