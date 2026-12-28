import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'droplet_edge_painter.dart';
import 'droplet_live_surface.dart';

/// 液态玻璃水滴透镜（公共渲染入口，单一渲染者）：静息水滴与按压放大
/// 水滴同一管线——`depth` = 0 即静息（零放大、恒定边带折射），depth>0
/// 即按压/拖拽放大的液态透镜。渲染配方只此一份，观感差异只由参数承担。
class LiquidDropletLens extends StatelessWidget {
  const LiquidDropletLens({
    super.key,
    required this.radius,
    required this.press,
    required this.depth,
    required this.band,
    required this.refract,
    required this.chroma,
    required this.isDark,
    this.tintInvert = true,
    this.thicknessShadow = false,
    this.iconImage,
    this.iconOrigin = Offset.zero,
    this.iconSize = Size.zero,
    this.iconAccent = const Color(0x00000000),
    this.pageImage,
    this.pageOrigin = Offset.zero,
    this.pageSize = Size.zero,
    this.snapshotImage,
    this.snapshotOriginPx = Offset.zero,
    this.snapshotExtentPx = Size.zero,
    this.barTop = 0,
    this.barBottom = 0,
    this.gapBand = 0,
    this.screenRect,
    this.saturation = 1.5,
    this.depthEffect = 0.0,
    this.edgeAmount = 0.0,
    this.specular = 0.12,
    this.dropletChroma,
  });

  /// 水滴半径（胶囊=短边/2）
  final double radius;

  /// 按压量 0..1（rim 高光/内阴影环渐强）
  final double press;

  /// 凸透镜深度 0..1（∝按压+速度 mf；0=静息零放大）
  final double depth;

  /// 边带厚度（逻辑 px；推荐配方 d×(10+20mf)/56，d=水滴直径）
  final double band;

  /// 边带折射量（逻辑 px；推荐配方 d×14/56×1.25 恒定全强度）
  final double refract;

  /// 色散强度（shader 内钳下限 0.5）
  final double chroma;

  final bool isDark;

  /// 水滴面 tint 按折射内容亮度动态反色（亮背景黑 10%/暗背景白 10%）
  final bool tintInvert;

  /// 静息深色底座水滴保留底部厚度阴影；透镜水滴传 false 防「烟熏圆」
  final bool thicknessShadow;

  /// 栏内容捕获纹理（采样器 1）；null 时仅折射玻璃面
  final ui.Image? iconImage;
  final Offset iconOrigin;
  final Size iconSize;
  final Color iconAccent;

  /// 页面原始内容捕获纹理（采样器 2）；null 时 shader 退回玻璃面分支
  final ui.Image? pageImage;
  final Offset pageOrigin;
  final Size pageSize;

  /// Chrome 缓存帧快照（采样器 3）：顶层透镜栏带折射源（实时 backdrop
  /// 采样不可靠设备的定格替代）；null = 实时 backdrop 路径
  final ui.Image? snapshotImage;
  final Offset snapshotOriginPx;
  final Size snapshotExtentPx;

  /// 栏条带全局 y 上/下缘（逻辑 px，上下缘各内缩 4px 由调用方完成）
  final double barTop;
  final double barBottom;

  /// 色散外溢带：水滴超出栏缘的溢出量
  final double gapBand;

  /// 屏幕坐标玻璃矩形直传（顶层 overlay 用）
  final Rect? screenRect;

  final double saturation;

  /// 透镜凸镜深度（0=零放大；树内按压放大透镜可传 1.0）
  final double depthEffect;

  /// shader 壳层边缘折射带厚（水滴分支不参与输出，保留透传兼容）
  final double edgeAmount;

  /// shader 壳层高光强度（保留透传兼容）
  final double specular;

  /// 色散强度显式覆盖（null 时取 max(0.5, chroma)）
  final double? dropletChroma;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        LiquidGlassSurface(
          radius: radius,
          screenRect: screenRect,
          refract: refract,
          chroma: chroma,
          blurSigma: 0,
          backgroundColor: dropletGlassTint(isDark),
          tintInvert: tintInvert,
          iconAccent: iconAccent,
          specular: specular,
          edgeAmount: edgeAmount,
          saturation: saturation,
          depthEffect: depthEffect,
          droplet: true,
          dropletDepth: depth.clamp(0.0, 1.0),
          dropletBand: band,
          dropletRefract: refract,
          dropletChroma: dropletChroma ?? math.max(0.5, chroma),
          dropletGapBand: math.max(0.0, gapBand),
          barTop: barTop,
          barBottom: barBottom,
          iconImage: iconImage,
          iconOrigin: iconOrigin,
          iconSize: iconSize,
          pageImage: pageImage,
          pageOrigin: pageOrigin,
          pageSize: pageSize,
          snapshotImage: snapshotImage,
          snapshotOriginPx: snapshotOriginPx,
          snapshotExtentPx: snapshotExtentPx,
          child: const SizedBox.expand(),
        ),
        CustomPaint(
          painter: DropletEdgePainter(
            press.clamp(0.0, 1.0),
            isDark,
            thicknessShadow: thicknessShadow,
          ),
        ),
      ],
    );
  }
}
