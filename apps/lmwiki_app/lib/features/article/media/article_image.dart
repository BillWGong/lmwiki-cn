/// 正文图片：按需加载、失败重试、点击查看大图。
///
/// 只展示原站附件地址（`MediaPolicy`），不做离线落盘，也不在列表/索引阶段预取。
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../../design_system/app_colors.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';
import '../../../core/link_launcher.dart';
import '../../../design_system/app_motion.dart';
import 'image_viewer.dart';
import 'media_loader.dart';

/// 一张可展示的图片描述（正文图片、图库缩略图共用）。
@immutable
class ArticleImageData {
  const ArticleImageData({
    required this.src,
    this.fullSrc,
    this.alt = '',
    this.caption = '',
    this.heroTag,
  });

  final String? src;
  final String? fullSrc;
  final String alt;
  final String caption;

  /// 全屏过渡用的 Hero 标识；同页重复时不复用。
  final Object? heroTag;

  Uri? get displayUri =>
      MediaPolicy.resolve(src ?? '') ?? MediaPolicy.resolve(fullSrc ?? '');

  Uri? get viewerUri => displayUri;
}

/// 正文中的单张图片。
class ArticleImage extends StatefulWidget {
  const ArticleImage({
    super.key,
    required this.src,
    this.fullSrc,
    this.alt = '',
    this.caption = '',
    this.media,
    this.fit = BoxFit.fitWidth,
    this.alignment = Alignment.topCenter,
    this.maxHeight,
    this.tappable = true,
    this.borderRadius = AppRadius.borderS,
    this.heroTag,
  });

  final String? src;
  final String? fullSrc;
  final String alt;
  final String caption;

  /// 为空时使用进程内共享加载器。
  final MediaLoader? media;

  final BoxFit fit;
  final Alignment alignment;
  final double? maxHeight;
  final bool tappable;
  final BorderRadius borderRadius;

  /// 与全屏查看器共享的 Hero 标识。
  final Object? heroTag;

  @override
  State<ArticleImage> createState() => _ArticleImageState();
}

class _ArticleImageState extends State<ArticleImage> {
  Future<Uint8List>? _future;
  Uri? _uri;
  int _attempt = 0;
  bool _visible = false;

  MediaLoader get _media => widget.media ?? MediaLoader.shared;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(ArticleImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.src != widget.src || oldWidget.fullSrc != widget.fullSrc) {
      _resolve();
    }
  }

  void _resolve() {
    final data = ArticleImageData(
      src: widget.src,
      fullSrc: widget.fullSrc,
      alt: widget.alt,
    );
    _uri = data.displayUri;
    _attempt = 0;
    _future = null;
    _visible = false;
  }

  /// 只有滚动到附近才真正请求图片，避免打开词条时批量下载。
  void _onVisible() {
    if (_visible) return;
    final uri = _uri;
    if (uri == null) return;
    _visible = true;
    final future = _media.load(uri);
    // 先挂一个处理器：FutureBuilder 要到下一帧才订阅，否则失败会被当作未处理异常。
    future.ignore();
    setState(() {
      _future = future;
    });
  }

  void _retry() {
    final uri = _uri;
    if (uri == null) return;
    _media.forget(uri);
    final future = _media.load(uri);
    future.ignore();
    setState(() {
      _attempt += 1;
      _future = future;
    });
  }

  void _openViewer() {
    if (!widget.tappable) return;
    final uri = _uri;
    if (uri == null) return;
    showImageViewer(
      context,
      images: <ArticleImageData>[
        ArticleImageData(
          src: uri.toString(),
          fullSrc: widget.fullSrc,
          alt: widget.alt,
          caption: widget.caption,
          heroTag: widget.heroTag,
        ),
      ],
      media: widget.media,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_uri == null) {
      return _ImageNotice(
        icon: Icons.broken_image_outlined,
        message: '这张图片无法在应用内显示',
      );
    }
    return _LazyVisibility(
      onVisible: _onVisible,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final targetWidth = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 360.0;
          final dpr = MediaQuery.devicePixelRatioOf(context);
          final cacheWidth = (targetWidth * dpr).round().clamp(240, 1440);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.tappable ? _openViewer : null,
            child: ClipRRect(
              borderRadius: widget.borderRadius,
              child: FutureBuilder<Uint8List>(
                future: _future,
                builder: (BuildContext context, AsyncSnapshot<Uint8List> snap) {
                  if (snap.hasError) {
                    final error = snap.error;
                    final retryable = error is MediaLoadError
                        ? error.retryable
                        : true;
                    final message = error is MediaLoadError
                        ? error.message
                        : (retryable ? '图片没有加载出来' : '这张图片暂时无法显示');
                    return _ImageFrame(
                      height: 132,
                      child: _ImageFailure(
                        message: message,
                        onRetry: retryable ? _retry : null,
                        onOpenExternal: retryable && _uri != null
                            ? () => openExternalLink(context, _uri!)
                            : null,
                      ),
                    );
                  }
                  final bytes = snap.data;
                  if (bytes == null) {
                    return const _ImageFrame(
                      height: 132,
                      child: Icon(Icons.image_outlined, size: 20),
                    );
                  }
                  final image = Image.memory(
                    bytes,
                    key: ValueKey<String>('article-image-$_attempt'),
                    width: double.infinity,
                    fit: widget.fit,
                    alignment: widget.alignment,
                    cacheWidth: cacheWidth,
                    gaplessPlayback: true,
                    semanticLabel: widget.alt.isNotEmpty
                        ? widget.alt
                        : (widget.caption.isNotEmpty ? widget.caption : '词条图片'),
                    // 解码完成前先占位，避免图片加载时正文跳动。
                    frameBuilder:
                        (
                          BuildContext context,
                          Widget child,
                          int? frame,
                          bool sync,
                        ) {
                          if (frame == null && !sync) {
                            return const _ImageFrame(
                              height: 132,
                              child: Icon(Icons.image_outlined, size: 20),
                            );
                          }
                          return child;
                        },
                    errorBuilder:
                        (BuildContext context, Object error, StackTrace? st) {
                          final uri = _uri;
                          if (uri != null) _media.recordDecodeFailure(uri);
                          return _ImageFrame(
                            height: 132,
                            child: _ImageFailure(
                              message: '这张图片暂时无法显示',
                              onRetry: _retry,
                            ),
                          );
                        },
                  );
                  return ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: widget.maxHeight ?? double.infinity,
                    ),
                    child: widget.heroTag == null ||
                            !AppMotion.sharedElementsEnabled(context)
                        ? image
                        : Hero(tag: widget.heroTag!, child: image),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 判断图片是否接近视口；只有接近时才触发加载。
///
/// 正文是 `ListView` 里的一个长 `Column`，所有图片组件会同时建立，
/// 若在 `initState` 直接请求，就会变成一次性批量下载。
class _LazyVisibility extends StatefulWidget {
  const _LazyVisibility({required this.child, required this.onVisible});

  final Widget child;
  final VoidCallback onVisible;

  /// 视口外的前置加载距离（逻辑像素）。
  static const double margin = 600;

  @override
  State<_LazyVisibility> createState() => _LazyVisibilityState();
}

class _LazyVisibilityState extends State<_LazyVisibility> {
  ScrollPosition? _position;
  bool _notified = false;
  bool _pending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (identical(position, _position)) return;
    _position?.removeListener(_onScroll);
    _position = position;
    _position?.addListener(_onScroll);
  }

  @override
  void dispose() {
    _position?.removeListener(_onScroll);
    super.dispose();
  }

  /// 滚动监听触发时布局还没更新，必须等到这一帧结束后再判断位置。
  void _onScroll() {
    if (_notified || _pending) return;
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      _check();
    });
  }

  void _check() {
    if (_notified || !mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final bottom = top + box.size.height;
    final height = MediaQuery.sizeOf(context).height;
    if (top - _LazyVisibility.margin > height ||
        bottom + _LazyVisibility.margin < 0) {
      return;
    }
    _notified = true;
    _position?.removeListener(_onScroll);
    widget.onVisible();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 图片位置说明（无图、无法展示、未加载）。
class _ImageNotice extends StatelessWidget {
  const _ImageNotice({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return _ImageFrame(
      height: 96,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: 18, color: context.colors.inkTertiary),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              message,
              style: context.text.caption.copyWith(
                color: context.colors.inkSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImageFrame extends StatelessWidget {
  const _ImageFrame({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      color: context.colors.surfaceAlt,
      alignment: Alignment.center,
      child: child,
    );
  }
}

class _ImageFailure extends StatelessWidget {
  const _ImageFailure({
    required this.message,
    this.onRetry,
    this.onOpenExternal,
  });

  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onOpenExternal;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          message,
          style: context.text.caption.copyWith(
            color: context.colors.inkSecondary,
          ),
          textAlign: TextAlign.center,
        ),
        if (onRetry != null || onOpenExternal != null)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 4,
            children: <Widget>[
              if (onRetry != null)
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, AppSpacing.touchTarget),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('重试'),
                ),
              if (onOpenExternal != null)
                TextButton(
                  onPressed: onOpenExternal,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, AppSpacing.touchTarget),
                    visualDensity: VisualDensity.compact,
                    foregroundColor: context.colors.inkSecondary,
                  ),
                  child: const Text('在浏览器打开'),
                ),
            ],
          ),
      ],
    );
  }
}
