/// 全屏图片查看器：双指缩放、拖动、双击缩放、多图切换。
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../design_system/app_motion.dart';
import 'article_image.dart';
import 'media_loader.dart';

/// 打开全屏查看器。
Future<void> showImageViewer(
  BuildContext context, {
  required List<ArticleImageData> images,
  int initialIndex = 0,
  MediaLoader? media,
}) {
  if (images.isEmpty) return Future<void>.value();
  final index = initialIndex.clamp(0, images.length - 1);
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: true,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (
        BuildContext context,
        Animation<double> animation,
        Animation<double> secondary,
      ) => ImageViewerPage(images: images, initialIndex: index, media: media),
      transitionsBuilder: (
        BuildContext context,
        Animation<double> animation,
        Animation<double> secondary,
        Widget child,
      ) => FadeTransition(opacity: animation, child: child),
    ),
  );
}

class ImageViewerPage extends StatefulWidget {
  const ImageViewerPage({
    super.key,
    required this.images,
    this.initialIndex = 0,
    this.media,
  });

  final List<ArticleImageData> images;
  final int initialIndex;
  final MediaLoader? media;

  @override
  State<ImageViewerPage> createState() => _ImageViewerPageState();
}

class _ImageViewerPageState extends State<ImageViewerPage> {
  late final PageController _controller;
  late int _index;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.images.length;
    final current = widget.images[_index];
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: PageView.builder(
              controller: _controller,
              physics: _zoomed
                  ? const NeverScrollableScrollPhysics()
                  : const PageScrollPhysics(),
              itemCount: total,
              onPageChanged: (int value) => setState(() {
                _index = value;
                _zoomed = false;
              }),
              itemBuilder: (BuildContext context, int index) => _ViewerPage(
                key: ValueKey<int>(index),
                image: widget.images[index],
                media: widget.media,
                onZoomChanged: (bool zoomed) {
                  if (_index != index) return;
                  if (_zoomed == zoomed) return;
                  setState(() => _zoomed = zoomed);
                },
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                    const Spacer(),
                    if (total > 1)
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Text(
                          '${_index + 1} / $total',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (current.caption.trim().isNotEmpty ||
              current.alt.trim().isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                color: Colors.black54,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    child: Text(
                      current.caption.trim().isNotEmpty
                          ? current.caption.trim()
                          : current.alt.trim(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ViewerPage extends StatefulWidget {
  const _ViewerPage({
    super.key,
    required this.image,
    required this.onZoomChanged,
    this.media,
  });

  final ArticleImageData image;
  final ValueChanged<bool> onZoomChanged;
  final MediaLoader? media;

  @override
  State<_ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<_ViewerPage>
    with SingleTickerProviderStateMixin {
  final TransformationController _transform = TransformationController();
  late final AnimationController _animation;
  Animation<Matrix4>? _tween;
  Offset _doubleTapPosition = Offset.zero;
  Future<Uint8List>? _future;
  int _attempt = 0;

  MediaLoader get _media => widget.media ?? MediaLoader.shared;

  @override
  void initState() {
    super.initState();
    _animation =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 200),
        )..addListener(() {
          final value = _tween?.value;
          if (value != null) _transform.value = value;
        });
    _transform.addListener(_reportZoom);
    _start();
  }

  void _start() {
    final uri = widget.image.displayUri;
    _future = uri == null ? null : _media.load(uri);
  }

  @override
  void dispose() {
    _transform.removeListener(_reportZoom);
    _transform.dispose();
    _animation.dispose();
    super.dispose();
  }

  void _reportZoom() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    widget.onZoomChanged(zoomed);
  }

  void _retry() {
    final uri = widget.image.displayUri;
    if (uri == null) return;
    _media.forget(uri);
    setState(() {
      _attempt += 1;
      _future = _media.load(uri);
    });
  }

  void _toggleZoom() {
    final current = _transform.value.getMaxScaleOnAxis();
    final target = current > 1.2 ? 1.0 : 2.5;
    final focal = _doubleTapPosition;
    final Matrix4 end;
    if (target == 1.0) {
      end = Matrix4.identity();
    } else {
      end = Matrix4.identity()
        ..translateByDouble(
          -focal.dx * (target - 1),
          -focal.dy * (target - 1),
          0,
          1,
        )
        ..scaleByDouble(target, target, 1, 1);
    }
    _tween = Matrix4Tween(
      begin: _transform.value,
      end: end,
    ).animate(CurvedAnimation(parent: _animation, curve: Curves.easeOut));
    _animation.forward(from: 0);
  }

  Widget _hero(Widget child) {
    final tag = widget.image.heroTag;
    if (tag == null || !AppMotion.sharedElementsEnabled(context)) return child;
    return Hero(tag: tag, child: child);
  }

  @override
  Widget build(BuildContext context) {
    final uri = widget.image.displayUri;
    if (uri == null) {
      return const Center(
        child: Text('这张图片无法在应用内显示', style: TextStyle(color: Colors.white70)),
      );
    }
    return FutureBuilder<Uint8List>(
      future: _future,
      builder: (BuildContext context, AsyncSnapshot<Uint8List> snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text('图片没有加载出来', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 8),
                TextButton(onPressed: _retry, child: const Text('重试')),
              ],
            ),
          );
        }
        final bytes = snapshot.data;
        if (bytes == null) {
          return const Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white70,
              ),
            ),
          );
        }
        return InteractiveViewer(
          transformationController: _transform,
          minScale: 1,
          maxScale: 4,
          boundaryMargin: const EdgeInsets.all(24),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTapDown: (TapDownDetails details) {
              _doubleTapPosition = details.localPosition;
            },
            onDoubleTap: _toggleZoom,
            child: SizedBox.expand(
              child: Center(
                child: _hero(
                  Image.memory(
                    bytes,
                    key: ValueKey<String>('viewer-image-$_attempt'),
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    semanticLabel: widget.image.alt.isNotEmpty
                        ? widget.image.alt
                        : (widget.image.caption.isNotEmpty
                              ? widget.image.caption
                              : '词条图片'),
                    errorBuilder:
                        (
                          BuildContext context,
                          Object error,
                          StackTrace? stack,
                        ) {
                          final uri = widget.image.displayUri;
                          if (uri != null) _media.recordDecodeFailure(uri);
                          return const Center(
                            child: Text(
                              '这张图片暂时无法显示',
                              style: TextStyle(color: Colors.white70),
                            ),
                          );
                        },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
