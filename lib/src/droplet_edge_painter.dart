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

    // Bilipai drawLiquidSphereSurface 同构（静息 p=0 也绘制）：
    // ① 整个胶囊内柔和径向高光 + 纵向高光/内影 + 左右侧缘压暗；
    // ② 一整圈连续 SweepGradient 胶囊描边（高光-中间-阴影-中间-高光），
    //    静息细而淡、按压渐强——绝不是两根分段硬白弧。
    final capsule = RRect.fromRectAndRadius(
      outer,
      Radius.circular(outer.height / 2),
    );
    final capsuleClip = Path()..addRRect(capsule);
    canvas.save();
    canvas.clipPath(capsuleClip);
    final moving = p;
    final centerGlow = 0.12 + 0.10 * moving;
    canvas.drawRect(
      outer,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 0.08),
          radius: 0.9,
          colors: [
            white.withValues(alpha: centerGlow),
            white.withValues(alpha: centerGlow * 0.35),
            white.withValues(alpha: 0),
          ],
        ).createShader(outer),
    );
    final edgeShade = 0.03 + 0.04 * moving;
    canvas.drawRect(
      outer,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.black.withValues(alpha: edgeShade),
            Colors.transparent,
            Colors.transparent,
            Colors.black.withValues(alpha: edgeShade),
          ],
          stops: const [0.0, 0.12, 0.88, 1.0],
        ).createShader(outer),
    );
    final verticalTop = (isDark ? 0.05 : 0.06) + 0.04 * moving;
    final verticalBottom = 0.04 + 0.05 * moving;
    canvas.drawRect(
      outer,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            white.withValues(alpha: verticalTop),
            Colors.transparent,
            Colors.black.withValues(alpha: verticalBottom),
          ],
        ).createShader(outer),
    );
    canvas.restore();

    // 连续 sweep 环（Bilipai ringAlpha 静息 0.16 / 移动 0.22，环宽 minDim*0.05）
    final ringAlpha = 0.16 + 0.08 * moving;
    final ringStroke = (size.shortestSide * 0.05).clamp(1.0, 5.0);
    final innerCapsule = RRect.fromRectAndRadius(
      outer.deflate(ringStroke * 0.5),
      Radius.circular((outer.height - ringStroke) / 2),
    );
    final ringHighlight = white.withValues(alpha: ringAlpha * (isDark ? 1.2 : 1.0));
    final ringMid = white.withValues(alpha: ringAlpha * 0.55);
    final ringShadow = Colors.black.withValues(alpha: ringAlpha * 0.45);
    canvas.drawRRect(
      innerCapsule,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringStroke
        ..shader = SweepGradient(
          center: Alignment.center,
          colors: [ringHighlight, ringMid, ringShadow, ringMid, ringHighlight],
        ).createShader(outer),
    );

    // 按压时按 thicknessShadow 开关决定是否加深底部厚度阴影（透镜态传 false
    // 防止烟熏圆）；径向辉光与垂直高光已在上文 Bilipai 表面段统一绘制
    if (p > 0.001 && thicknessShadow) {
      canvas.drawRect(
        outer,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.transparent,
              Colors.black.withValues(alpha: isDark ? 0.10 : 0.08),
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
