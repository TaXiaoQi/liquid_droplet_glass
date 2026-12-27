import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'liquid_glass_render.dart';
import 'liquid_glass_types.dart';

/// [RenderLiquidGlass] 的轻量 Widget 封装（背景渲染层，放在内容 Stack 底层）。
class LiquidGlassRenderBox extends LeafRenderObjectWidget {
  const LiquidGlassRenderBox({
    super.key,
    this.shader,
    this.radius = 28,
    this.refract = 0,
    this.chroma = 0,
    this.blurSigma = 0,
    this.backgroundColor = const Color(0x18FFFFFF),
    this.specular = 0,
    this.edgeAmount = 0,
    this.saturation = 1.0,
    this.depthEffect = 0.0,
    this.dropletLens,
    this.droplet = false,
    this.dropletDepth = 0,
    this.dropletBand = 0,
    this.dropletRefract = 0,
    this.dropletChroma = 0,
    this.dropletGapBand = 0,
    this.tintInvert = false,
    this.barTop = 0,
    this.barBottom = 0,
    this.iconImage,
    this.iconOrigin = Offset.zero,
    this.iconSize = Size.zero,
    this.iconAccent = const Color(0x00000000),
    this.pageImage,
    this.pageOrigin = Offset.zero,
    this.pageSize = Size.zero,
    this.screenRect,
    this.snapshotImage,
    this.snapshotOriginPx = Offset.zero,
    this.snapshotExtentPx = Size.zero,
    this.chromeSnapshot,
    this.chromeSnapshotIsRegion = false,
    this.chromeSnapshotRegion,
    this.chromeSnapshotDpr = 0,
    this.snapshotBlend = 0,
    this.bootBlend = 1.0,
    this.freshBackdrop = false,
    this.solidOnly = false,
    this.skipBlur = false,
    this.skipLiveShader = false,
    this.preferDirectFrame = false,
    this.directFrameImage,
    this.directFrameRegion,
    this.directFrameDpr = 0,
    this.freezeUnregisteredOrigin = false,
    this.useChromeFrame = false,
    this.scrollOffset = 0,
    this.scrollOffsetOf,
    this.staticOriginOf,
    this.onBoxAttached,
    this.onBoxDetached,
    this.repaintListenable,
  });

  final ui.FragmentShader? shader;
  final double radius,
      refract,
      chroma,
      blurSigma,
      specular,
      edgeAmount,
      saturation,
      depthEffect;
  final Color backgroundColor;
  final GlassDropletLens? dropletLens;
  final bool droplet;
  final double dropletDepth,
      dropletBand,
      dropletRefract,
      dropletChroma,
      dropletGapBand;
  final bool tintInvert;
  final double barTop, barBottom;
  final ui.Image? iconImage;
  final Offset iconOrigin;
  final Size iconSize;
  final Color iconAccent;
  final ui.Image? pageImage;
  final Offset pageOrigin;
  final Size pageSize;
  final Rect? screenRect;
  final ui.Image? snapshotImage;
  final Offset snapshotOriginPx;
  final Size snapshotExtentPx;
  final ui.Image? chromeSnapshot;
  final bool chromeSnapshotIsRegion;
  final Rect? chromeSnapshotRegion;
  final double chromeSnapshotDpr, snapshotBlend, bootBlend;
  final bool freshBackdrop,
      solidOnly,
      skipBlur,
      skipLiveShader,
      preferDirectFrame;
  final ui.Image? directFrameImage;
  final Rect? directFrameRegion;
  final double directFrameDpr;
  final bool freezeUnregisteredOrigin, useChromeFrame;
  final double scrollOffset;
  final double Function()? scrollOffsetOf;
  final Offset? Function(RenderBox)? staticOriginOf;
  final void Function(RenderBox)? onBoxAttached, onBoxDetached;
  final Listenable? repaintListenable;

  void _apply(RenderLiquidGlass r, BuildContext context) {
    r
      ..shader = shader
      ..radius = radius
      ..refract = refract
      ..chroma = chroma
      ..blurSigma = blurSigma
      ..backgroundColor = backgroundColor
      ..specular = specular
      ..edgeAmount = edgeAmount
      ..saturation = saturation
      ..depthEffect = depthEffect
      ..dropletLens = dropletLens
      ..droplet = droplet
      ..dropletDepth = dropletDepth
      ..dropletBand = dropletBand
      ..dropletRefract = dropletRefract
      ..dropletChroma = dropletChroma
      ..dropletGapBand = dropletGapBand
      ..tintInvert = tintInvert
      ..barTop = barTop
      ..barBottom = barBottom
      ..iconImage = iconImage
      ..iconOrigin = iconOrigin
      ..iconSize = iconSize
      ..iconAccent = iconAccent
      ..pageImage = pageImage
      ..pageOrigin = pageOrigin
      ..pageSize = pageSize
      ..screenRect = screenRect
      ..snapshotImage = snapshotImage
      ..snapshotOriginPx = snapshotOriginPx
      ..snapshotExtentPx = snapshotExtentPx
      ..chromeSnapshot = chromeSnapshot
      ..chromeSnapshotIsRegion = chromeSnapshotIsRegion
      ..chromeSnapshotRegion = chromeSnapshotRegion
      ..chromeSnapshotDpr = chromeSnapshotDpr
      ..snapshotBlend = snapshotBlend
      ..bootBlend = bootBlend
      ..freshBackdrop = freshBackdrop
      ..solidOnly = solidOnly
      ..skipBlur = skipBlur
      ..skipLiveShader = skipLiveShader
      ..preferDirectFrame = preferDirectFrame
      ..directFrameImage = directFrameImage
      ..directFrameRegion = directFrameRegion
      ..directFrameDpr = directFrameDpr
      ..freezeUnregisteredOrigin = freezeUnregisteredOrigin
      ..useChromeFrame = useChromeFrame
      ..devicePixelRatio = MediaQuery.devicePixelRatioOf(context)
      ..viewDpr = View.of(context).devicePixelRatio
      ..scrollOffset = scrollOffset
      ..scrollOffsetOf = scrollOffsetOf
      ..staticOriginOf = staticOriginOf
      ..onBoxAttached = onBoxAttached
      ..onBoxDetached = onBoxDetached
      ..repaintListenable = repaintListenable;
  }

  @override
  RenderLiquidGlass createRenderObject(BuildContext context) {
    final r = RenderLiquidGlass();
    _apply(r, context);
    return r;
  }

  @override
  void updateRenderObject(
      BuildContext context, RenderLiquidGlass renderObject) {
    _apply(renderObject, context);
  }
}
