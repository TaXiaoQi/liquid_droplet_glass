import 'package:flutter/material.dart';

/// 水滴玻璃面 rim 高光描边：中央径向辉光 + 纵向透光/厚度阴影 + 按压
/// 内阴影环。静息 p=0 不绘制（静息观感由 tint 对比自然显形）。
class DropletEdgePainter extends CustomPainter {
  const DropletEdgePainter(this.progress, this.isDark,
      {this.thicknessShadow = true});

  final double progress;
  final bool isDark;

  /// 底部「厚度阴影」渐变开关：放大水滴（透镜态）关闭——放大的水滴带
  /// 阴影读成烟熏圆；静息深色底座水滴保留
  final bool thicknessShadow;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0) return;
    if (size.width <= 0 || size.height <= 0) return;
    final outer = Offset.zero & size;
    const white = Colors.white;

    // 中央径向高光：中心亮→外缘消失。白量 0.06-0.16：白膜过重会把
    // 镜内折射糊成奶白平面
    final glow = 0.06 + 0.10 * p;
    canvas.drawRect(
      outer,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 0.08),
          radius: 0.9,
          colors: [
            white.withValues(alpha: glow),
            white.withValues(alpha: glow * 0.35),
            white.withValues(alpha: 0),
          ],
        ).createShader(outer),
    );

    // 纵向渐变：顶部透光 → 底部厚度阴影（thicknessShadow=false 时
    // 底部黑量归零，只留顶部透光）
    canvas.drawRect(
      outer,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            white.withValues(alpha: (isDark ? 0.04 : 0.05) + 0.02 * p),
            white.withValues(alpha: 0),
            Colors.black.withValues(
              alpha: thicknessShadow
                  ? (isDark ? 0.10 : 0.08) * (0.5 + 0.5 * p)
                  : 0,
            ),
          ],
        ).createShader(outer),
    );

    // 内阴影环：radius = 8dp·progress、黑 15%、整体 alpha = progress
    // ——玻璃厚度贴边暗带随按压渐强。实现为外扩环模糊
    final shadowR = 8.0 * p;
    if (shadowR > 0.5) {
      final ring = Path()
        ..fillType = PathFillType.evenOdd
        ..addRRect(
          RRect.fromRectAndRadius(outer, Radius.circular(size.height / 2)),
        )
        ..addRRect(
          RRect.fromRectAndRadius(
            outer.inflate(shadowR),
            Radius.circular(size.height / 2 + shadowR),
          ),
        );
      canvas.drawPath(
        ring,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.15 * p)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadowR * 0.5),
      );
    }
  }

  @override
  bool shouldRepaint(DropletEdgePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.isDark != isDark;
}
