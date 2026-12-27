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
    if (size.width <= 0 || size.height <= 0) return;
    final outer = Offset.zero & size;
    const white = Colors.white;

    // 静息透镜轮廓（p=0 也绘制）：外侧极轻悬浮影 + 上缘镜面高光细弧 + 下缘内折
    // 射暗弧。白底栏面上没有 rim 的话静息水滴只能是一块灰片，补上这套玻璃
    // 厚度与反光语言后静息水滴在浅/深底栏上都能显形；按压态在其上渐强。
    final capsule = RRect.fromRectAndRadius(
      outer.deflate(1.2),
      Radius.circular((outer.height - 2.4) / 2),
    );
    final shadowPath = Path()
      ..addRRect(capsule.shift(const Offset(0, 1.6)));
    canvas.drawPath(
      shadowPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = Colors.black.withValues(alpha: isDark ? 0.22 : 0.10)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4),
    );
    final clipPath = Path()..addRRect(capsule);
    canvas.save();
    canvas.clipPath(clipPath);
    // 上半圈镜面高光弧
    canvas.drawArc(
      Rect.fromLTWH(1.5, 1.0, outer.width - 3.0, outer.height * 1.85),
      3.14159 * 1.04,
      3.14159 * 0.92,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = white.withValues(alpha: isDark ? 0.40 : 0.62)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8),
    );
    // 下半圈内折射暗弧
    canvas.drawArc(
      Rect.fromLTWH(1.5, -outer.height * 0.85, outer.width - 3.0, outer.height * 1.85),
      3.14159 * 0.12,
      3.14159 * 0.76,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = Colors.black.withValues(alpha: isDark ? 0.14 : 0.10)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
    );
    canvas.restore();

    // 全按压时才叠的中央辉光权重降低，避免静息白膜盖折射
    final glow = 0.12 * p;

    if (p > 0.001) {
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
    }

    if (p > 0.001) {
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
    }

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
