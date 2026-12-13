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
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_top_bar.dart';
import 'official_session.dart';
import 'official_web_entry.dart';

class OfficialWebPage extends ConsumerStatefulWidget {
  const OfficialWebPage({super.key, required this.url, required this.title});

  final Uri url;
  final String title;

  @override
  ConsumerState<OfficialWebPage> createState() => _OfficialWebPageState();
}

class _OfficialWebPageState extends ConsumerState<OfficialWebPage> {
  late final WebViewController _controller;
  bool _loading = true;
  String? _error;
  int _progress = 0;
  Color? _backgroundColor;

  /// 本次打开页面期间是否观察到「刚刚登录成功」，用于给出返回入口。
  bool _signInObserved = false;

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
            unawaited(_checkSession());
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

  /// 只读取官方页面自身显示的登录状态。
  ///
  /// 不读取用户名以外的账号资料、不读取表单值或 Cookie；
  /// 脚本失败或没有标记时保持「无法确认」，不当作未登录。
  Future<void> _checkSession() async {
    try {
      final raw = await _controller.runJavaScriptReturningResult(
        sessionProbeScript,
      );
      if (!mounted) return;
      final result = SessionProbeResult.fromRaw(raw);
      final before = ref.read(officialSessionProvider).status;
      ref.read(officialSessionProvider.notifier).report(result);
      if (result.status == OfficialSessionStatus.signedIn &&
          before != OfficialSessionStatus.signedIn &&
          mounted) {
        setState(() => _signInObserved = true);
      }
    } catch (_) {
      // 检查失败不阻断页面使用，也不据此声称已登录或未登录。
    }
  }

  /// 系统返回与顶栏返回都优先走官方网页历史；没有历史才关闭页面。
  Future<void> _handleBack() async {
    if (await _controller.canGoBack()) {
      await _controller.goBack();
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(officialSessionProvider);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        unawaited(_handleBack());
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: <Widget>[
              AppTopBar(
                title: widget.title,
                close: true,
                onBack: _handleBack,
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
                status: session.status,
                progress: _progress,
                loading: _loading,
              ),
              if (_signInObserved && session.isSignedIn)
                _SignedInBanner(
                  name: session.identity?.name,
                  onReturn: () => Navigator.of(context).pop(),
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
                    child: Text(session.isSignedIn ? '完成并返回' : '完成'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 登录成功后的返回入口：官方网页已确认会话，明确提示可以回到 App。
class _SignedInBanner extends StatelessWidget {
  const _SignedInBanner({required this.onReturn, this.name});

  final VoidCallback onReturn;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final who = name == null || name!.trim().isEmpty ? '' : '，${name!.trim()}';
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        0,
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: context.colors.surfaceAlt,
        border: Border.all(color: context.colors.line),
        borderRadius: AppRadius.borderM,
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.check_circle_outline, size: 18, color: context.colors.success),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              '官方页面已确认登录$who',
              style: context.text.caption.copyWith(
                color: context.colors.inkSecondary,
              ),
            ),
          ),
          TextButton(onPressed: onReturn, child: const Text('返回应用')),
        ],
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
      OfficialSessionStatus.expired => '官方会话已结束',
      OfficialSessionStatus.unavailable => '暂时无法确认会话',
      OfficialSessionStatus.unverified => '会话状态以官方页面为准',
    };
    final statusColor = switch (status) {
      OfficialSessionStatus.signedIn => context.colors.success,
      OfficialSessionStatus.signedOut => context.colors.inkTertiary,
      OfficialSessionStatus.expired => context.colors.danger,
      _ => context.colors.inkSecondary,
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
