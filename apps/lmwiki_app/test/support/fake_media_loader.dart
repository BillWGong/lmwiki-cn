/// 图片加载替身：返回固定 PNG 字节，不产生任何网络请求。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:lmwiki_app/features/article/media/media_loader.dart';

/// 1×1 透明 PNG，足够让 `Image.memory` 走完解码路径。
const String onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

class FakeMediaLoader extends MediaLoader {
  FakeMediaLoader({this.error, Uint8List? bytes})
    : bytes = bytes ?? base64Decode(onePixelPng);

  /// 非空时所有请求都失败（用于验证失败与重试）。
  Object? error;

  /// 成功时返回的图片字节。
  final Uint8List bytes;

  final List<Uri> requests = <Uri>[];

  @override
  Future<Uint8List> load(Uri url) {
    requests.add(url);
    final failure = error;
    if (failure != null) {
      return Future<Uint8List>.error(failure);
    }
    return Future<Uint8List>.value(bytes);
  }

  @override
  void forget(Uri url) {
    requests.remove(url);
  }

  @override
  void close() {}
}
