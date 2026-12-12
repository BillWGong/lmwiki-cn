/// 动态：Phase 4 实现，当前为明确的开发阶段占位。
library;

import 'package:flutter/material.dart';

import '../../design_system/components/states.dart';

class ActivityPage extends StatelessWidget {
  const ActivityPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('动态')),
      body: const EmptyState(
        icon: Icons.dynamic_feed_outlined,
        title: '动态栏目还未上线',
        hint: '这里将按时间展示词条的新建、编辑与发现记录，数据来自站点公开页面。',
      ),
    );
  }
}
