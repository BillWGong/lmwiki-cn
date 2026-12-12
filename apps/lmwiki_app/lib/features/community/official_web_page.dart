/// 官方网页协作容器（Phase 5.1 PoC）。
///
/// 目标：在应用内打开 Wikidot 官方登录、词条编辑、论坛回复等页面，
/// 由官方页面管理账号与会话；客户端只承载页面，不接管凭据。
///
/// 安全边界（ADR 0020）：
/// - 只允许 `www.wikidot.com` 与主站的 HTTPS 顶层导航；
/// - 不注入 JavaScript Bridge，不读取/导出 Cookie；
/// - 关闭文件访问、混合内容与自动媒体播放；
/// - 只用一个布尔检查判断官方页面是否显示「未登录」，不读取账号资料；
/// - 操作结果以官方页面为准，返回 App 不冒充发布成功。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_top_bar.dart';
import 'official_web_entry.dart';

/// 官方页面的会话状态。只描述官方页面显示，不产生 App 原生登录态。
enum OfficialSessionStatus { unknown, signedOut, signedIn }

class OfficialWebPage extends StatefulWidget {
  const OfficialWebPage({super.key, required this.url, required this.title});

  final Uri url;
  final String title;

  @override
  State<OfficialWebPage> createState() => _OfficialWebPageState();
}

class _OfficialWebPageState extends State<OfficialWebPage> {
  late final WebViewController _controller;
  OfficialSessionStatus _status = OfficialSessionStatus.unknown;
  bool _loading = true;
  String? _error;
  int _progress = 0;
  Color? _backgroundColor;

  @override
  void initState() {
    super.initState();
    // 控制器只在 initState 建一次：这里不能读取 Theme 等 InheritedWidget，
    // 否则会触发「dependOnInheritedWidgetOfExactType before initState completed」。
    _controller = _createController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 主题色只更新 WebView 背景，不重建控制器与页面状态。
    final background = Theme.of(context).colorScheme.surface;
    if (_backgroundColor == background) return;
    _backgroundColor = background;
    unawaited(_controller.setBackgroundColor(background));
  }

  WebViewController _createController() {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onPageStarted: (String url) {
            if (mounted) {
              setState(() {
                _loading = true;
                _error = null;
              });
            }
          },
          onPageFinished: (String url) {
            if (!mounted) return;
            setState(() => _loading = false);
            unawaited(_checkSession(url));
          },
          onWebResourceError: (WebResourceError error) {
            if (error.isForMainFrame == false || !mounted) return;
            setState(() {
              _loading = false;
              _error = error.description;
            });
          },
          onNavigationRequest: (NavigationRequest request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.prevent;
            // 子框架（登录控件、验证码等）放行；顶层导航必须留在官方域名。
            if (!request.isMainFrame) return NavigationDecision.navigate;
            if (isOfficialWebUri(uri)) return NavigationDecision.navigate;
            _showBlocked(uri);
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(widget.url);

    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      unawaited(platform.setAllowFileAccess(false));
      unawaited(platform.setMixedContentMode(MixedContentMode.neverAllow));
      unawaited(platform.setMediaPlaybackRequiresUserGesture(true));
    }
    return controller;
  }

  void _showBlocked(Uri uri) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('已阻止离开 Wikidot 官方页面：${uri.host}')));
  }

  /// 只做一个布尔判断：官方页面是否明确显示「未登录」/「已登录」。
  ///
  /// 不读取用户名、Cookie、表单值或任何账号资料；结果仅用于提示，
  /// 不代表客户端获得了原生登录态。
  Future<void> _checkSession(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host != 'www.wikidot.com') return;
    if (!uri.path.startsWith('/account')) return;
    try {
      final result = await _controller.runJavaScriptReturningResult('''
(function () {
  var text = (document.body && document.body.innerText) || '';
  if (text.indexOf('To access account preferences') >= 0) return 'signed_out';
  if (document.querySelector('a[href*="logout"], .login-status-sign-out')) {
    return 'signed_in';
  }
  return 'unknown';
})()
''');
      if (!mounted) return;
      final value = result.toString().replaceAll('"', '');
      final next = switch (value) {
        'signed_in' => OfficialSessionStatus.signedIn,
        'signed_out' => OfficialSessionStatus.signedOut,
        _ => OfficialSessionStatus.unknown,
      };
      if (next != _status) setState(() => _status = next);
    } catch (_) {
      // 检查失败不阻断页面使用，也不据此声称已登录。
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            AppTopBar(
              title: widget.title,
              close: true,
              onBack: () => Navigator.of(context).pop(),
              actions: <Widget>[
                IconButton(
                  tooltip: '刷新',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => _controller.reload(),
                ),
                IconButton(
                  tooltip: '在系统浏览器打开',
                  icon: const Icon(Icons.open_in_new),
                  onPressed: () async {
                    final current = await _controller.currentUrl();
                    if (!context.mounted) return;
                    final uri = current == null
                        ? widget.url
                        : Uri.tryParse(current) ?? widget.url;
                    await openExternalLink(context, uri);
                  },
                ),
              ],
            ),
            _OfficialBar(
              host: widget.url.host,
              status: _status,
              progress: _progress,
              loading: _loading,
            ),
            Expanded(
              child: _error == null
                  ? WebViewWidget(controller: _controller)
                  : _OfficialError(
                      onRetry: () {
                        setState(() => _error = null);
                        unawaited(_controller.reload());
                      },
                      onOpenBrowser: () =>
                          openExternalLink(context, widget.url),
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  AppSpacing.sm,
                ),
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('完成'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OfficialError extends StatelessWidget {
  const _OfficialError({required this.onRetry, required this.onOpenBrowser});

  final VoidCallback onRetry;
  final VoidCallback onOpenBrowser;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.page),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.cloud_off, size: 32, color: context.colors.inkTertiary),
            const SizedBox(height: AppSpacing.md),
            Text('无法加载官方页面', style: context.text.subheading),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '请检查网络后重试，或在系统浏览器中打开。',
              style: context.text.caption.copyWith(
                color: context.colors.inkSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                OutlinedButton(
                  onPressed: onOpenBrowser,
                  child: const Text('在浏览器打开'),
                ),
                const SizedBox(width: AppSpacing.sm),
                FilledButton(onPressed: onRetry, child: const Text('重试')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OfficialBar extends StatelessWidget {
  const _OfficialBar({
    required this.host,
    required this.status,
    required this.progress,
    required this.loading,
  });

  final String host;
  final OfficialSessionStatus status;
  final int progress;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final statusText = switch (status) {
      OfficialSessionStatus.signedIn => '官方页面显示已登录',
      OfficialSessionStatus.signedOut => '官方页面显示未登录',
      OfficialSessionStatus.unknown => '会话状态以官方页面为准',
    };
    final statusColor = switch (status) {
      OfficialSessionStatus.signedIn => context.colors.success,
      OfficialSessionStatus.signedOut => context.colors.inkTertiary,
      OfficialSessionStatus.unknown => context.colors.inkSecondary,
    };
    return Column(
      children: <Widget>[
        if (loading)
          LinearProgressIndicator(
            value: progress <= 0 || progress >= 100 ? null : progress / 100,
            minHeight: 2,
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
              Icon(
                Icons.verified_user_outlined,
                size: 16,
                color: context.colors.inkSecondary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  host,
                  style: context.text.micro.copyWith(
                    color: context.colors.inkSecondary,
                  ),
                ),
              ),
              Text(
                statusText,
                style: context.text.micro.copyWith(color: statusColor),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }
}
