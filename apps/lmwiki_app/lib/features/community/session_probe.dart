/// 一次性的隐藏会话探测。
///
/// 应用重启后 WebView 的 Cookie 仍在，但 App 不读取 Cookie；
/// 这里在 1×1 的隐藏 WebView 中加载官方账号页，由页面自身显示的
/// 登录状态得出结论。失败只标记「暂时无法确认」，不当作未登录。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'official_session.dart';
import 'official_web_entry.dart';

class SessionProbe extends ConsumerStatefulWidget {
  const SessionProbe({super.key, this.timeout = const Duration(seconds: 12)});

  /// 验证上限：页面加载、脚本执行或网络卡住时都必须结束，不能无限转圈。
  final Duration timeout;

  @override
  ConsumerState<SessionProbe> createState() => _SessionProbeState();
}

class _SessionProbeState extends ConsumerState<SessionProbe> {
  late final WebViewController _controller;
  Timer? _timeout;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (String url) => unawaited(_probe()),
          onWebResourceError: (WebResourceError error) {
            if (error.isForMainFrame == false) return;
            _finish(
              const SessionProbeResult(
                status: OfficialSessionStatus.unavailable,
                evidence: 'webview-error',
                message: '官方页面加载失败，暂时无法确认会话',
              ),
            );
          },
        ),
      )
      ..loadRequest(OfficialSessionProbeUrl.accountActivity);
    _timeout = Timer(widget.timeout, () {
      _finish(
        SessionProbeResult(
          status: OfficialSessionStatus.unavailable,
          evidence: 'timeout',
          message: '验证超时（${widget.timeout.inSeconds} 秒），暂时无法确认会话',
        ),
      );
    });
    final platform = _controller.platform;
    if (platform is AndroidWebViewController) {
      unawaited(platform.setAllowFileAccess(false));
      unawaited(platform.setMixedContentMode(MixedContentMode.neverAllow));
      unawaited(platform.setMediaPlaybackRequiresUserGesture(true));
    }
  }

  Future<void> _probe() async {
    if (_done) return;
    try {
      final raw = await _controller.runJavaScriptReturningResult(
        sessionProbeScript,
      );
      _finish(SessionProbeResult.fromRaw(raw));
    } catch (_) {
      _finish(SessionProbeResult.unavailable);
    }
  }

  void _finish(SessionProbeResult result) {
    if (_done || !mounted) return;
    _done = true;
    _timeout?.cancel();
    ref.read(officialSessionProvider.notifier).report(result);
    setState(() {});
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return const SizedBox.shrink();
    // 不参与布局与交互，只让平台视图完成一次官方页面加载。
    return SizedBox(
      width: 1,
      height: 1,
      child: IgnorePointer(
        child: ExcludeSemantics(child: WebViewWidget(controller: _controller)),
      ),
    );
  }
}
