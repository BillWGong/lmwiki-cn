/// 方向策略：默认竖屏；用户开启实验性横屏后允许随设备旋转。
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bootstrap/app_providers.dart';
import 'app_settings.dart';

class OrientationPolicy extends ConsumerStatefulWidget {
  const OrientationPolicy({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<OrientationPolicy> createState() => _OrientationPolicyState();
}

class _OrientationPolicyState extends ConsumerState<OrientationPolicy> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _apply(ref.read(settingsProvider).value ?? AppSettings.defaults);
    });
  }

  void _apply(AppSettings settings) {
    unawaited(
      SystemChrome.setPreferredOrientations(
        settings.landscapeEnabled
            ? const <DeviceOrientation>[
                DeviceOrientation.portraitUp,
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]
            : const <DeviceOrientation>[DeviceOrientation.portraitUp],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AppSettings>>(settingsProvider, (
      AsyncValue<AppSettings>? previous,
      AsyncValue<AppSettings> next,
    ) {
      final settings = next.value;
      if (settings != null) _apply(settings);
    });
    return widget.child;
  }
}
