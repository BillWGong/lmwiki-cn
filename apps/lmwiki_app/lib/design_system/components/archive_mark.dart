/// 品牌印记：一枚缺格的档案胶片。
///
/// 四格里缺一格，用青绿圆点标记「失传/待发现」；只作为品牌识别，
/// 不承载状态信息。图标由 CustomPainter 绘制，避免额外图片资源。
library;

import 'package:flutter/material.dart';

import '../app_colors.dart';

class ArchiveMark extends StatelessWidget {
  const ArchiveMark({super.key, this.size = 26});

  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: 'LMWiki CN',
      image: true,
      child: CustomPaint(
        size: Size.square(size),
        painter: _ArchiveMarkPainter(ink: colors.ink, accent: colors.accent),
      ),
    );
  }
}

class _ArchiveMarkPainter extends CustomPainter {
  const _ArchiveMarkPainter({required this.ink, required this.accent});

  final Color ink;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width;
    final border = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final frame = Paint()..color = ink;
    final missing = Paint()..color = accent;

    final outer = Rect.fromLTWH(0.7, 0.7, unit - 1.4, unit - 1.4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer, const Radius.circular(2.5)),
      border,
    );

    final inset = unit * 0.22;
    final gap = unit * 0.09;
    final cell = (unit - inset * 2 - gap) / 2;
    final left = inset;
    final top = inset;
    final right = inset + cell + gap;
    final bottom = inset + cell + gap;

    void fill(double x, double y) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, cell, cell),
          const Radius.circular(0.8),
        ),
        frame,
      );
    }

    fill(left, top);
    fill(right, top);
    fill(left, bottom);

    // 缺失的一格：只留一个青绿点，像档案里被挖走的画面。
    canvas.drawCircle(
      Offset(right + cell / 2, bottom + cell / 2),
      cell * 0.22,
      missing,
    );
  }

  @override
  bool shouldRepaint(_ArchiveMarkPainter oldDelegate) =>
      oldDelegate.ink != ink || oldDelegate.accent != accent;
}
