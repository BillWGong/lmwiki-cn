/// 测试用 WebView 平台实现。
///
/// 只实现官方协作容器实际调用的方法：不启动原生 WebView，也不联网。
library;

import 'package:flutter/widgets.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

class FakeWebViewPlatform extends WebViewPlatform {
  int controllerCreations = 0;
  FakeWebViewController? lastController;

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) {
    return FakeNavigationDelegate(params);
  }

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) {
    controllerCreations += 1;
    final controller = FakeWebViewController(params);
    lastController = controller;
    return controller;
  }

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) {
    return FakeWebViewWidget(params);
  }
}

class FakeWebViewController extends PlatformWebViewController {
  FakeWebViewController(super.params) : super.implementation();

  LoadRequestParams? loadedRequest;
  JavaScriptMode? javaScriptMode;
  Color? backgroundColor;
  PlatformNavigationDelegate? navigationDelegate;
  int reloadCount = 0;

  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    loadedRequest = params;
  }

  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {
    javaScriptMode = mode;
  }

  @override
  Future<void> setBackgroundColor(Color color) async {
    backgroundColor = color;
  }

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate delegate,
  ) async {
    navigationDelegate = delegate;
  }

  @override
  Future<void> reload() async {
    reloadCount += 1;
  }

  @override
  Future<String?> currentUrl() async => loadedRequest?.uri.toString();

  @override
  Future<Object> runJavaScriptReturningResult(String javaScript) async {
    return '"unknown"';
  }
}

class FakeNavigationDelegate extends PlatformNavigationDelegate {
  FakeNavigationDelegate(super.params) : super.implementation();

  NavigationRequestCallback? onNavigationRequest;
  PageEventCallback? onPageStarted;
  PageEventCallback? onPageFinished;
  ProgressCallback? onProgress;
  WebResourceErrorCallback? onWebResourceError;

  @override
  Future<void> setOnNavigationRequest(
    NavigationRequestCallback callback,
  ) async {
    onNavigationRequest = callback;
  }

  @override
  Future<void> setOnPageStarted(PageEventCallback callback) async {
    onPageStarted = callback;
  }

  @override
  Future<void> setOnPageFinished(PageEventCallback callback) async {
    onPageFinished = callback;
  }

  @override
  Future<void> setOnProgress(ProgressCallback callback) async {
    onProgress = callback;
  }

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback callback) async {
    onWebResourceError = callback;
  }
}

class FakeWebViewWidget extends PlatformWebViewWidget {
  FakeWebViewWidget(super.params) : super.implementation();

  static const Key widgetKey = ValueKey<String>('fake-webview');

  @override
  Widget build(BuildContext context) => const SizedBox.expand(key: widgetKey);
}
