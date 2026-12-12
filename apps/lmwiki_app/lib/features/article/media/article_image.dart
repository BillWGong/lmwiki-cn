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
  });

  final String? src;
  final String? fullSrc;
  final String alt;
  final String caption;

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

  @override
  State<ArticleImage> createState() => _ArticleImageState();
}

class _ArticleImageState extends State<ArticleImage> {
  Future<Uint8List>? _future;
  Uri? _uri;
  int _attempt = 0;

  MediaLoader get _media => widget.media ?? MediaLoader.shared;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(ArticleImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.src != widget.src || oldWidget.fullSrc != widget.fullSrc) {
      _start();
    }
  }

  void _start() {
    final data = ArticleImageData(
      src: widget.src,
      fullSrc: widget.fullSrc,
      alt: widget.alt,
    );
    _uri = data.displayUri;
    _attempt = 0;
    _future = _uri == null ? null : _media.load(_uri!);
  }

  void _retry() {
    final uri = _uri;
    if (uri == null) return;
    _media.forget(uri);
    setState(() {
      _attempt += 1;
      _future = _media.load(uri);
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
    return LayoutBuilder(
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
                  return _ImageFrame(
                    height: 132,
                    child: _ImageFailure(
                      message: retryable ? '图片没有加载出来' : '这张图片暂时无法显示',
                      onRetry: retryable ? _retry : null,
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
                return ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: widget.maxHeight ?? double.infinity,
                  ),
                  child: Image.memory(
                    bytes,
                    key: ValueKey<String>('article-image-$_attempt'),
                    width: double.infinity,
                    fit: widget.fit,
                    alignment: widget.alignment,
                    cacheWidth: cacheWidth,
                    gaplessPlayback: true,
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
                          return _ImageFrame(
                            height: 132,
                            child: _ImageFailure(
                              message: '这张图片暂时无法显示',
                              onRetry: _retry,
                            ),
                          );
                        },
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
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
  const _ImageFailure({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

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
        if (onRetry != null)
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, AppSpacing.touchTarget),
              visualDensity: VisualDensity.compact,
            ),
            child: const Text('重试'),
          ),
      ],
    );
  }
}
