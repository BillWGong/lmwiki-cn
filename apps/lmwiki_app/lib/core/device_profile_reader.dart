/// 读取 Android 公开设备能力（Phase 5.4.2）。
///
/// 只取低内存标识、总内存、刷新率、省电与温控；不读取 IMEI、MAC、
/// 序列号、硬件指纹或任何账号信息。平台不支持时返回 [DeviceProfile.unknown]。
library;

import 'package:flutter/services.dart';

import 'motion_profile.dart';

class DeviceProfileReader {
  const DeviceProfileReader({
    this.channel = const MethodChannel('community.lmwiki.lmwiki_app/device'),
  });

  final MethodChannel channel;

  Future<DeviceProfile> read() async {
    try {
      final map = await channel.invokeMapMethod<String, Object?>('profile');
      if (map == null) return DeviceProfile.unknown;
      return DeviceProfile.fromMap(map);
    } on MissingPluginException {
      return DeviceProfile.unknown;
    } on PlatformException {
      return DeviceProfile.unknown;
    }
  }

  /// 请求使用设备支持的最高刷新率；不支持时静默忽略。
  Future<void> setHighRefreshRate(bool enabled) async {
    try {
      await channel.invokeMethod<void>('setHighRefreshRate', <String, Object?>{
        'enabled': enabled,
      });
    } on MissingPluginException {
      // 桌面或测试环境没有该通道。
    } on PlatformException {
      // 设备不允许切换模式时保持系统默认。
    }
  }
}
