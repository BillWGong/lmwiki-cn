/// 官方媒体嵌入（当前仅哔哩哔哩站外播放器）。
///
/// 安全边界（`docs/adr/0018`）：
/// - WebView 只加载 `player.bilibili.com/player.html`，导航逐跳校验；
/// - 不注入任何来自 Wiki 正文的脚本，不暴露 JavaScript Bridge；
/// - 关闭文件访问与混合内容，媒体播放需要用户手势；
/// - 用户点击后才创建播放器，默认不自动播放，多个视频不会同时加载。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../../design_system/app_colors.dart';
import '../../../design_system/app_motion.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';

/// 测试可替换的播放器构造函数。
typedef EmbedPlayerBuilder = Widget Function(
  BuildContext context,
  EmbedPlayback playback,
);

/// 交给播放器的信息。
@immutable
class EmbedPlayback {
  const EmbedPlayback({
    required this.uri,
    required this.title,
    required this.sourceUri,
    required this.onOpenSource,
  });

  final Uri uri;
  final String title;
  final Uri? sourceUri;
  final ValueChanged<Uri> onOpenSource;
}

/// 正文中的媒体嵌入：海报 → 点击播放 → 失败恢复。
class MediaEmbed extends StatefulWidget {
  const MediaEmbed({
    super.key,
    required this.block,
    required this.onOpenExternal,
    this.playerBuilder,
  });

  final EmbedBlock block;
  final ValueChanged<Uri> onOpenExternal;
  final EmbedPlayerBuilder? playerBuilder;

  @override
  State<MediaEmbed> createState() => _MediaEmbedState();
}

class _MediaEmbedState extends State<MediaEmbed> with WidgetsBindingObserver {
  bool _active = false;
  bool _failed = false;
  bool _loading = false;
  WebViewController? _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(MediaEmbed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.block.src != widget.block.src) {
      _active = false;
      _failed = false;
      _loading = false;
      _controller = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pause();
    super.dispose();
  }

  _Resolved _resolve() {
    final stored = widget.block.embedUrl;
    if (stored != null && stored.isNotEmpty) {
      return _Resolved(
        embedUri: Uri.tryParse(stored),
        canonicalUri: _parse(widget.block.canonicalUrl),
        title: widget.block.title,
        videoId: widget.block.videoId,
        available: true,
      );
    }
    // 旧缓存没有新字段：按同样规则重新解析。
    final resolved = EmbedPolicy.resolveEmbed(widget.block.src);
    return _Resolved(
      embedUri: resolved.embedUrl,
      canonicalUri: _parse(widget.block.canonicalUrl) ?? resolved.canonicalUrl,
      title: widget.block.title,
      videoId: resolved.videoId,
      available: resolved.availability == 'available',
    );
  }

  static Uri? _parse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return EmbedPolicy.resolve(raw);
  }

  Future<void> _pause() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      // 只执行我们自己的暂停脚本，不执行来自 Wiki 正文的任何脚本。
      await controller.runJavaScript(
        'document.querySelectorAll("video").forEach(function(v){v.pause();});',
      );
    } catch (_) {
      // 播放器已销毁或页面尚未就绪：忽略。
    }
  }

  void _activate(EmbedPlayback playback) {
    setState(() {
      _active = true;
      _failed = false;
      _loading = true;
    });
    if (widget.playerBuilder == null) {
      _controller ??= _createController(playback);
    }
  }

  void _onPlayerError() {
    if (!mounted) return;
    setState(() {
      _failed = true;
      _loading = false;
    });
  }

  void _onPlayerFinished() {
    if (!mounted) return;
    setState(() => _loading = false);
  }

  void _retry(EmbedPlayback playback) {
    _controller = null;
    setState(() {
      _failed = false;
      _active = true;
      _loading = true;
    });
    if (widget.playerBuilder == null) {
      _controller = _createController(playback);
    }
  }

  WebViewController _createController(EmbedPlayback playback) {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF000000))
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (NavigationRequest request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.prevent;
            // 官方播放器（含移动端自动跳转的 mbplayer）正常加载。
            if (uri.scheme == 'https' &&
                EmbedPolicy.isAllowedPlayerNavigation(uri)) {
              return NavigationDecision.navigate;
            }
            if (uri.scheme == 'about') return NavigationDecision.navigate;
            // 其余导航一律阻止。**不在这里打开系统浏览器**：
            // 播放器内部的自动跳转不是用户意图，静默拦截即可；
            // 需要外链时由界面上的「在哔哩哔哩观看」明确触发。
            return NavigationDecision.prevent;
          },
          onPageFinished: (String url) => _onPlayerFinished(),
          onWebResourceError: (WebResourceError error) {
            if (error.isForMainFrame == false) return;
            _onPlayerError();
          },
        ),
      )
      ..loadRequest(playback.uri);

    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      unawaited(platform.setMediaPlaybackRequiresUserGesture(true));
      unawaited(platform.setAllowFileAccess(false));
      unawaited(platform.setMixedContentMode(MixedContentMode.neverAllow));
    }
    return controller;
  }

  void _openFullscreen(EmbedPlayback playback) {
    _pause();
    Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (BuildContext context) => EmbedFullscreenPage(
          playback: playback,
          controllerFactory: _createController,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolved = _resolve();
    final playback = resolved.embedUri == null
        ? null
        : EmbedPlayback(
            uri: resolved.embedUri!,
            title: resolved.title.isEmpty ? '哔哩哔哩视频' : resolved.title,
            sourceUri: resolved.canonicalUri,
            onOpenSource: widget.onOpenExternal,
          );

    if (playback == null) {
      return _EmbedNotice(
        icon: widget.block.mediaType == 'audio'
            ? Icons.audiotrack_outlined
            : Icons.ondemand_video_outlined,
        title: widget.block.title.isEmpty
            ? (widget.block.mediaType == 'audio' ? '音频' : '嵌入内容')
            : widget.block.title,
        message: '此内容无法在应用内播放',
        sourceUri: resolved.canonicalUri,
        onOpenExternal: widget.onOpenExternal,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.paragraph),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ClipRRect(
            borderRadius: AppRadius.borderS,
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: AnimatedSwitcher(
                duration: AppMotion.resolve(context, AppMotion.normal),
                child: _failed
                    ? _EmbedFailure(
                        key: const ValueKey<String>('embed-failed'),
                        onRetry: () => _retry(playback),
                        playback: playback,
                      )
                    : _active
                    ? _ActivePlayer(
                        key: const ValueKey<String>('embed-player'),
                        playback: playback,
                        controller: _controller,
                        builder: widget.playerBuilder,
                        loading: _loading,
                        onFullscreen: () => _openFullscreen(playback),
                      )
                    : _EmbedPoster(
                        key: const ValueKey<String>('embed-poster'),
                        playback: playback,
                        onPlay: () => _activate(playback),
                      ),
              ),
            ),
          ),
          if (widget.block.caption != null &&
              widget.block.caption!.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                widget.block.caption!.trim(),
                style: context.text.caption.copyWith(
                  color: context.colors.inkTertiary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

final class _Resolved {
  const _Resolved({
    required this.embedUri,
    required this.canonicalUri,
    required this.title,
    required this.videoId,
    required this.available,
  });

  final Uri? embedUri;
  final Uri? canonicalUri;
  final String title;
  final String? videoId;
  final bool available;
}

/// 视频海报：用户点击后才创建播放器。
class _EmbedPoster extends StatelessWidget {
  const _EmbedPoster({super.key, required this.playback, required this.onPlay});

  final EmbedPlayback playback;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Material(
          color: colors.mediaBackdrop,
          child: InkWell(
            onTap: onPlay,
            child: Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: colors.accent,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: 32,
                  color: colors.onMedia,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: AppSpacing.md,
          right: AppSpacing.md,
          top: AppSpacing.md,
          child: Text(
            playback.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall.copyWith(color: colors.onMedia),
          ),
        ),
        if (playback.sourceUri != null)
          Positioned(
            left: AppSpacing.xs,
            bottom: AppSpacing.xs,
            child: TextButton(
              onPressed: () => playback.onOpenSource(playback.sourceUri!),
              style: TextButton.styleFrom(
                foregroundColor: colors.onMedia,
                minimumSize: const Size(0, AppSpacing.touchTarget),
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('在哔哩哔哩观看'),
            ),
          ),
      ],
    );
  }
}

class _ActivePlayer extends StatelessWidget {
  const _ActivePlayer({
    super.key,
    required this.playback,
    required this.controller,
    required this.onFullscreen,
    required this.loading,
    this.builder,
  });

  final EmbedPlayback playback;
  final WebViewController? controller;
  final VoidCallback onFullscreen;
  final bool loading;
  final EmbedPlayerBuilder? builder;

  @override
  Widget build(BuildContext context) {
    final custom = builder;
    final player = custom != null
        ? custom(context, playback)
        : (controller == null
              ? const ColoredBox(color: Color(0xFF000000))
              : WebViewWidget(controller: controller!));
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        player,
        if (loading)
          const ColoredBox(
            color: Color(0xFF000000),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white70,
                ),
              ),
            ),
          ),
        _FullscreenButton(onPressed: onFullscreen),
      ],
    );
  }
}

class _FullscreenButton extends StatelessWidget {
  const _FullscreenButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: AppSpacing.xs,
      bottom: AppSpacing.xs,
      child: IconButton(
        tooltip: '全屏播放',
        onPressed: onPressed,
        iconSize: 20,
        style: IconButton.styleFrom(
          foregroundColor: context.colors.onMedia,
          backgroundColor: const Color(0x66000000),
          minimumSize: const Size(
            AppSpacing.touchTarget,
            AppSpacing.touchTarget,
          ),
        ),
        icon: const Icon(Icons.fullscreen_rounded),
      ),
    );
  }
}

class _EmbedFailure extends StatelessWidget {
  const _EmbedFailure({
    super.key,
    required this.playback,
    required this.onRetry,
  });

  final EmbedPlayback playback;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ColoredBox(
      color: colors.mediaBackdrop,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              '视频暂时无法播放',
              style: context.text.caption.copyWith(color: colors.onMedia),
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpacing.sm,
              children: <Widget>[
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(foregroundColor: colors.onMedia),
                  child: const Text('重试'),
                ),
                if (playback.sourceUri != null)
                  TextButton(
                    onPressed: () => playback.onOpenSource(playback.sourceUri!),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.onMedia,
                    ),
                    child: const Text('在浏览器打开'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 无法内嵌的媒体：只提供真实可用的外部入口。
class _EmbedNotice extends StatelessWidget {
  const _EmbedNotice({
    required this.icon,
    required this.title,
    required this.message,
    required this.onOpenExternal,
    this.sourceUri,
  });

  final IconData icon;
  final String title;
  final String message;
  final Uri? sourceUri;
  final ValueChanged<Uri> onOpenExternal;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.paragraph),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: AppRadius.borderS,
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20, color: colors.inkSecondary),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: context.text.bodySmall, maxLines: 2),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  message,
                  style: context.text.micro.copyWith(color: colors.inkTertiary),
                ),
              ],
            ),
          ),
          if (sourceUri != null)
            TextButton(
              onPressed: () => onOpenExternal(sourceUri!),
              child: const Text('打开'),
            ),
        ],
      ),
    );
  }
}

/// 全屏播放：沉浸式 + 横屏，退出时恢复系统界面与正文阅读位置。
class EmbedFullscreenPage extends StatefulWidget {
  const EmbedFullscreenPage({
    super.key,
    required this.playback,
    required this.controllerFactory,
  });

  final EmbedPlayback playback;
  final WebViewController Function(EmbedPlayback) controllerFactory;

  @override
  State<EmbedFullscreenPage> createState() => _EmbedFullscreenPageState();
}

class _EmbedFullscreenPageState extends State<EmbedFullscreenPage>
    with WidgetsBindingObserver {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = widget.controllerFactory(widget.playback);
    _enterFullscreen();
  }

  Future<void> _enterFullscreen() async {
    await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  Future<void> _exitFullscreen() async {
    await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _controller.runJavaScript(
        'document.querySelectorAll("video").forEach(function(v){v.pause();});',
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_exitFullscreen());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: <Widget>[
          Positioned.fill(child: WebViewWidget(controller: _controller)),
          Positioned(
            left: 0,
            top: 0,
            child: SafeArea(
              child: IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
