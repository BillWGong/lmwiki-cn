/// 浏览器选择（Phase 5.3）。
///
/// Android 上区分三种打开方式：
/// - 内置 WebView：官方协作页与需要读取会话的场景；
/// - 浏览器内嵌窗口（Custom Tabs）：由已安装浏览器自行渲染；
/// - 外部浏览器：普通 ACTION_VIEW。
///
/// 客户端不能替换 Android System WebView 的内核提供者；
/// Custom Tabs 只是浏览器的内嵌窗口，不是 WebView 内核。
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 一个可选的浏览器。
final class WebBrowserOption {
  const WebBrowserOption({
    required this.package,
    required this.label,
    this.isDefault = false,
    this.supportsCustomTabs = false,
  });

  final String package;
  final String label;
  final bool isDefault;
  final bool supportsCustomTabs;
}

final webBrowserServiceProvider = Provider<WebBrowserService>(
  (Ref ref) => const WebBrowserService(),
  name: 'webBrowserService',
);

class WebBrowserService {
  const WebBrowserService();

  static const MethodChannel _channel = MethodChannel(
    'community.lmwiki.lmwiki_app/web',
  );

  /// 支持 Custom Tabs 的浏览器；无平台实现（测试/桌面）时返回空表。
  Future<List<WebBrowserOption>> customTabsBrowsers() =>
      _list('listCustomTabsBrowsers');

  /// 能处理 https 链接的全部浏览器。
  Future<List<WebBrowserOption>> browsers() => _list('listBrowsers');

  Future<bool> openCustomTab(Uri uri, {String? package}) =>
      _open('openCustomTab', uri, package);

  Future<bool> openExternal(Uri uri, {String? package}) =>
      _open('openExternal', uri, package);

  Future<List<WebBrowserOption>> _list(String method) async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>(method);
      if (raw == null) return const <WebBrowserOption>[];
      return raw
          .whereType<Map>()
          .map((Map item) => _option(item.cast<Object?, Object?>()))
          .where((WebBrowserOption item) => item.package.isNotEmpty)
          .toList(growable: false);
    } on PlatformException {
      return const <WebBrowserOption>[];
    } on MissingPluginException {
      return const <WebBrowserOption>[];
    }
  }

  Future<bool> _open(String method, Uri uri, String? package) async {
    if (uri.scheme != 'https') return false;
    try {
      final result = await _channel.invokeMethod<bool>(method, <String, Object?>{
        'url': uri.toString(),
        'package': package,
      });
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static WebBrowserOption _option(Map<Object?, Object?> map) =>
      WebBrowserOption(
        package: '${map['package'] ?? ''}',
        label: '${map['label'] ?? map['package'] ?? ''}',
        isDefault: map['isDefault'] == true,
        supportsCustomTabs: map['supportsCustomTabs'] == true,
      );
}
