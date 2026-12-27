import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

/// 兼容回调类型（旧面板 backing 交叉淡变叠加层回调签名）。
typedef BackingOverlayCallback = void Function(
    PaintingContext context, Offset offset);

/// 面板内嵌水滴透镜配置（逻辑屏幕坐标；渲染器按 viewDpr 转物理像素）。
@immutable
class GlassDropletLens {
  const GlassDropletLens({
    required this.center,
    required this.radius,
    required this.depth,
    required this.band,
    required this.refract,
    required this.chroma,
    this.iconImage,
    this.iconOrigin = Offset.zero,
    this.iconSize = Size.zero,
  });

  final Offset center;
  final double radius;
  final double depth;
  final double band;
  final double refract;
  final double chroma;
  final ui.Image? iconImage;
  final Offset iconOrigin;
  final Size iconSize;

  @override
  bool operator ==(Object other) =>
      other is GlassDropletLens &&
      other.center == center &&
      other.radius == radius &&
      other.depth == depth &&
      other.band == band &&
      other.refract == refract &&
      other.chroma == chroma &&
      identical(other.iconImage, iconImage) &&
      other.iconOrigin == iconOrigin &&
      other.iconSize == iconSize;

  @override
  int get hashCode => Object.hash(
        center,
        radius,
        depth,
        band,
        refract,
        chroma,
        iconImage,
        iconOrigin,
        iconSize,
      );
}

bool liquidImageAlive(ui.Image? image) =>
    image != null && (!kDebugMode || !image.debugDisposed);

ui.ImageFilter downscaledLiquidBlur(double sigma, int downscale) {
  final d = downscale.toDouble();
  return ui.ImageFilter.compose(
    outer: ui.ImageFilter.matrix(
      Matrix4.diagonal3Values(d, d, 1).storage,
    ),
    inner: ui.ImageFilter.compose(
      outer: ui.ImageFilter.blur(sigmaX: sigma / d, sigmaY: sigma / d),
      inner: ui.ImageFilter.matrix(
        Matrix4.diagonal3Values(1 / d, 1 / d, 1).storage,
      ),
    ),
  );
}

/// 连续曲率（超椭圆）路径：胶囊 n=2，非胶囊 n=2.2，与 shader SDF 同口径。
Path liquidGlassSquirclePath(
  Rect rect,
  double radius, {
  double radiusScale = 1.0,
}) {
  final shortest = rect.shortestSide;
  final isCapsule = radius >= shortest / 2 - 0.5;
  final n = isCapsule ? 2.0 : 2.2;
  final r = isCapsule
      ? shortest / 2
      : (radius * radiusScale).clamp(0.0, shortest / 2);
  final path = Path();
  if (r <= 0.5) {
    path.addRect(rect);
    return path;
  }
  const segs = 36;
  final l = rect.left, t = rect.top, rt = rect.right, b = rect.bottom;
  double sp(double v) => math.pow(v, 2 / n).toDouble();
  path.moveTo(l, t + r);
  for (var i = 1; i <= segs; i++) {
    final u = math.pi / 2 * i / segs;
    path.lineTo(l + r - r * sp(math.cos(u)), t + r - r * sp(math.sin(u)));
  }
  path.lineTo(rt - r, t);
  for (var i = 1; i <= segs; i++) {
    final u = math.pi / 2 * i / segs;
    path.lineTo(rt - r + r * sp(math.sin(u)), t + r - r * sp(math.cos(u)));
  }
  path.lineTo(rt, b - r);
  for (var i = 1; i <= segs; i++) {
    final u = math.pi / 2 * i / segs;
    path.lineTo(rt - r + r * sp(math.cos(u)), b - r + r * sp(math.sin(u)));
  }
  path.lineTo(l + r, b);
  for (var i = 1; i <= segs; i++) {
    final u = math.pi / 2 * i / segs;
    path.lineTo(l + r - r * sp(math.sin(u)), b - r + r * sp(math.cos(u)));
  }
  path.close();
  return path;
}
