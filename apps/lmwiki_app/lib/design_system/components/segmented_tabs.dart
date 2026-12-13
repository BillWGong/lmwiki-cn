/// 下划线式分段导航：用于「动态 / 论坛」「收藏 / 历史 / 离线」。
library;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_motion.dart';
import '../app_typography.dart';

class AppSegmentedTabs<T> extends StatelessWidget {
  const AppSegmentedTabs({
    super.key,
    required this.values,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  final List<T> values;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    assert(values.length == labels.length);
    final colors = context.colors;
    final selectedIndex = values.indexOf(selected);
    final alignment = values.length <= 1
        ? 0.0
        : ((selectedIndex < 0 ? 0 : selectedIndex) / (values.length - 1)) * 2 -
              1;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: <Widget>[
          Row(
            children: <Widget>[
              for (var index = 0; index < values.length; index++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: values[index] == selected,
                    label: labels[index],
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: () => onChanged(values[index]),
                      child: SizedBox(
                        height: 44,
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: AppMotion.resolve(
                              context,
                              AppMotion.fast,
                            ),
                            style: context.text.caption.copyWith(
                              fontSize: 13,
                              color: values[index] == selected
                                  ? colors.ink
                                  : colors.inkSecondary,
                              fontWeight: values[index] == selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                            child: Text(labels[index]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          AnimatedAlign(
            alignment: Alignment(alignment, 1),
            duration: AppMotion.resolve(context, AppMotion.fast),
            curve: AppMotion.statusCurve,
            child: Container(
              width: 28,
              height: 2,
              decoration: BoxDecoration(
                color: colors.accent,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
