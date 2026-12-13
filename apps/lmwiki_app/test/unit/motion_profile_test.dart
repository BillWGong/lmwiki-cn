/// 性能模式与动效配置（Phase 5.4.2）。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_app/core/motion_profile.dart';

void main() {
  group('智能匹配', () {
    test('无法读取设备信息时按均衡档', () {
      expect(
        MotionConfig.smartTier(DeviceProfile.unknown),
        PerformanceMode.balanced,
      );
    });

    test('低内存、省电或明显温控降为省电档', () {
      for (final device in <DeviceProfile>[
        const DeviceProfile(lowRam: true, available: true),
        const DeviceProfile(totalMemoryMb: 2048, available: true),
        const DeviceProfile(powerSaver: true, available: true),
        const DeviceProfile(thermalStatus: 4, available: true),
      ]) {
        expect(MotionConfig.smartTier(device), PerformanceMode.battery);
      }
    });

    test('高刷或大内存设备使用高性能档', () {
      expect(
        MotionConfig.smartTier(
          const DeviceProfile(refreshRate: 120, available: true),
        ),
        PerformanceMode.high,
      );
      expect(
        MotionConfig.smartTier(
          const DeviceProfile(totalMemoryMb: 8192, available: true),
        ),
        PerformanceMode.high,
      );
    });

    test('普通设备保持均衡档', () {
      expect(
        MotionConfig.smartTier(
          const DeviceProfile(
            totalMemoryMb: 4096,
            refreshRate: 60,
            available: true,
          ),
        ),
        PerformanceMode.balanced,
      );
    });

    test('持续掉帧只降档不升档', () {
      expect(
        MotionConfig.demote(PerformanceMode.high),
        PerformanceMode.balanced,
      );
      expect(
        MotionConfig.demote(PerformanceMode.balanced),
        PerformanceMode.battery,
      );
      expect(
        MotionConfig.demote(PerformanceMode.battery),
        PerformanceMode.battery,
      );
      expect(
        MotionConfig.demote(PerformanceMode.ultra),
        PerformanceMode.ultra,
      );
    });
  });

  group('档位预设', () {
    test('省电档关闭非必要动效', () {
      final config = MotionConfig.preset(PerformanceMode.battery);
      expect(config.pageTransitions, isFalse);
      expect(config.sharedElements, isFalse);
      expect(config.blurEffects, isFalse);
      expect(config.microInteractions, isFalse);
      expect(config.enabledCount, 0);
    });

    test('均衡档保留核心转场与共享元素', () {
      final config = MotionConfig.preset(PerformanceMode.balanced);
      expect(config.pageTransitions, isTrue);
      expect(config.sharedElements, isTrue);
      expect(config.listFade, isTrue);
      expect(config.springAnimations, isFalse);
      expect(config.blurEffects, isFalse);
    });

    test('高性能与极致档逐级增加高级效果', () {
      final high = MotionConfig.preset(PerformanceMode.high);
      expect(high.springAnimations, isTrue);
      expect(high.highRefreshRate, isTrue);
      expect(high.blurEffects, isFalse);
      final ultra = MotionConfig.preset(PerformanceMode.ultra);
      expect(ultra.blurEffects, isTrue);
      expect(ultra.enabledCount, 8);
    });
  });

  group('序列化', () {
    test('自定义开关可往返且坏字段回退均衡档', () {
      final custom = MotionConfig.balanced.copyWith(
        blurEffects: true,
        springAnimations: true,
        highRefreshRate: true,
      );
      final restored = MotionConfig.fromJson(custom.toJson());
      expect(restored, custom);
      expect(MotionConfig.fromJson('bad'), MotionConfig.balanced);
      expect(
        MotionConfig.fromJson(<String, Object?>{'blurEffects': 'yes'}),
        MotionConfig.balanced,
      );
    });

    test('设置文件保存性能模式与自定义开关', () {
      final settings = AppSettings.defaults.copyWith(
        performanceMode: PerformanceMode.custom,
        customMotion: MotionConfig.battery.copyWith(listFade: true),
        landscapeEnabled: true,
        officialAccount: OfficialAccountCache(
          name: 'H_W',
          profileUrl: 'https://www.wikidot.com/user:info/h-w',
          avatarUrl: 'https://www.wikidot.com/avatar.php?userid=1',
          verifiedAt: DateTime.utc(2026, 12, 13, 8),
        ),
      );
      final restored = AppSettings.fromJson(settings.toJson());
      expect(restored.performanceMode, PerformanceMode.custom);
      expect(restored.customMotion.listFade, isTrue);
      expect(restored.customMotion.microInteractions, isFalse);
      expect(restored.landscapeEnabled, isTrue);
      expect(restored.officialAccount?.name, 'H_W');
      expect(restored.officialAccount?.verifiedAt, DateTime.utc(2026, 12, 13, 8));

      // 旧版设置没有这些字段时使用默认值。
      final legacy = AppSettings.fromJson(<String, Object?>{'theme': 'dark'});
      expect(legacy.performanceMode, PerformanceMode.smart);
      expect(legacy.customMotion, MotionConfig.balanced);
      expect(legacy.officialAccount, isNull);
    });
  });
}
