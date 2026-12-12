/// 搜索输入框（`DESIGN_SYSTEM.md` 5.2）：40 高、radiusM、带清除按钮。
library;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_spacing.dart';
import '../app_typography.dart';

class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.hintText = '搜索标题、标签',
    this.autofocus = false,
    this.focusNode,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final String hintText;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (BuildContext context, TextEditingValue value, Widget? _) {
          return TextField(
            controller: controller,
            focusNode: focusNode,
            autofocus: autofocus,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            textInputAction: TextInputAction.search,
            style: context.text.bodySmall.copyWith(color: context.colors.ink),
            decoration: InputDecoration(
              hintText: hintText,
              prefixIcon: Icon(
                Icons.search,
                size: 18,
                color: context.colors.inkTertiary,
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 36,
                minHeight: AppSpacing.touchTarget,
              ),
              suffixIcon: value.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '清除',
                      icon: Icon(
                        Icons.close,
                        size: 16,
                        color: context.colors.inkTertiary,
                      ),
                      onPressed: () {
                        controller.clear();
                        onClear?.call();
                      },
                    ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
            ),
          );
        },
      ),
    );
  }
}
