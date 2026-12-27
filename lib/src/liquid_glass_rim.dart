import 'package:flutter/material.dart';

import 'liquid_glass_types.dart';

/// iOS Liquid Glass 风格统一 rim 精修壳（纯前景 CustomPaint，不画投影）：
/// 顶部泛光 + 浅色左上高光弧 + 纵向渐变 rim 描边，形状与玻璃裁剪同为 squircle。
Widget liquidGlassShell(
  BuildContext context, {
  required Widget child,
  double radius = 999,
  double borderWidth = 0.8,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return CustomPaint(
    foregroundPainter: _LiquidGlassRimPainter(
      isDark: isDark,
      radius: radius,
      strokeWidth: borderWidth,
    ),
    child: child,
  );
}

class _LiquidGlassRimPainter extends CustomPainter {
  _LiquidGlassRimPainter({
    required this.isDark,
    required this.radius,
    required this.strokeWidth,
  });

  final bool isDark;
  final double radius;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = Offset.zero & size;
    final shortest = outer.shortestSide;
    if (shortest <= 0) return;
    final rr = liquidGlassSquirclePath(
      outer.deflate(strokeWidth / 2),
      radius.clamp(0.0, shortest / 2),
    );

    final glossHeight = shortest.clamp(0.0, outer.height * 0.55);
    final gloss = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: isDark ? 0.014 : 0.09),
          Colors.white.withValues(alpha: isDark ? 0.005 : 0.03),
          Colors.white.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, outer.width, glossHeight));
    canvas.drawPath(rr, gloss);

    if (!isDark) {
      final metrics = rr.computeMetrics().toList();
      if (metrics.isNotEmpty) {
        final m = metrics.first;
        final arcPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8)
          ..color = Colors.white.withValues(alpha: 0.22);
        final start = m.length * 0.06;
        final span = m.length * 0.20;
        canvas.drawPath(
          m.extractPath(start, (start + span).clamp(0.0, m.length)),
          arcPaint,
        );
      }
    }

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = isDark ? 1.0 : 1.2
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, isDark ? 0.5 : 1.4);
    const white = Colors.white;
    const black = Colors.black;
    paint.shader = isDark
        ? LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              white.withValues(alpha: 0.22),
              white.withValues(alpha: 0.03),
              white.withValues(alpha: 0.02),
              white.withValues(alpha: 0.13),
            ],
          ).createShader(outer)
        : LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              white.withValues(alpha: 0.42),
              white.withValues(alpha: 0.10),
              black.withValues(alpha: 0.03),
              black.withValues(alpha: 0.18),
            ],
          ).createShader(outer);
    canvas.drawPath(rr, paint);
  }

  @override
  bool shouldRepaint(_LiquidGlassRimPainter old) =>
      old.isDark != isDark ||
      old.radius != radius ||
      old.strokeWidth != strokeWidth;
}
