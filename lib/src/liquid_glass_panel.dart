import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'droplet_texture.dart';
import 'liquid_glass_program.dart';
import 'liquid_glass_render_box.dart';
import 'liquid_glass_types.dart';

/// 通用液态玻璃面板/卡片/胶囊组件：由公开库统一 [RenderLiquidGlass] 渲染
/// 背景，前景内容使用连续曲率（squircle）路径裁剪。
///
/// 纯参数设计：缓存帧、快照、滚动偏移、转场静默/跳过模糊等均通过参数传入，
/// 不监听宿主全局单例，也不创建常驻 Ticker。
class LiquidGlassPanel extends StatefulWidget {
  const LiquidGlassPanel({
    super.key,
    this.shader,
    this.radius = 28,
    this.refract = 12,
    this.chroma = 0.2,
    this.blurSigma = 12,
    this.backgroundColor = const Color(0x18FFFFFF),
    this.specular = 0.2,
    this.edgeAmount = 16,
    this.saturation = 1.0,
    this.depthEffect = 0.0,
    this.dropletLens,
    this.child,
    this.chromeSnapshot,
    this.chromeSnapshotIsRegion = false,
    this.snapshotRegion,
    this.snapshotIsFullScreen = false,
    this.snapshotDpr = 0,
    this.snapshotBlend = 0,
    this.snapshotImage,
    this.snapshotOriginPx = Offset.zero,
    this.snapshotExtentPx = Size.zero,
    this.bootBlend = 1.0,
    this.skipLiveBlur = false,
    this.transientStaticMode = false,
    this.forceFreshBackdrop = false,
    this.alwaysLive = false,
    this.solidOnly = false,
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

  /// 可选外部共享 FragmentShader；不传时面板自行从共享 program 懒加载。
  final ui.FragmentShader? shader;

  final double radius;
  final double refract;
  final double chroma;
  final double blurSigma;
  final Color backgroundColor;
  final double specular;
  final double edgeAmount;
  final double saturation;
  final double depthEffect;
  final GlassDropletLens? dropletLens;
  final Widget? child;

  /// 转场/chrome 缓存帧（绘制本面区域裁剪，或与实时渲染交叉淡变）。
  final ui.Image? chromeSnapshot;
  final bool chromeSnapshotIsRegion;
  final Rect? snapshotRegion;
  final bool snapshotIsFullScreen;
  final double snapshotDpr;

  /// 缓存帧权重：1=纯缓存帧，0=纯实时渲染，0..1 为交叉淡变。
  final double snapshotBlend;

  /// 转场快照采样纹理（sampler 3 / uSnapTex）：提供时 shader 改走非
  /// backdrop 的 ImageFilterLayer。
  final ui.Image? snapshotImage;
  final Offset snapshotOriginPx;
  final Size snapshotExtentPx;

  final double bootBlend;
  final bool skipLiveBlur;
  final bool transientStaticMode;
  final bool forceFreshBackdrop;
  final bool alwaysLive;
  final bool solidOnly;
  final bool preferDirectFrame;
  final ui.Image? directFrameImage;
  final Rect? directFrameRegion;
  final double directFrameDpr;
  final bool freezeUnregisteredOrigin;
  final bool useChromeFrame;
  final double scrollOffset;
  final double Function()? scrollOffsetOf;
  final Offset? Function(RenderBox)? staticOriginOf;
  final void Function(RenderBox)? onBoxAttached;
  final void Function(RenderBox)? onBoxDetached;
  final Listenable? repaintListenable;

  @override
  State<LiquidGlassPanel> createState() => _LiquidGlassPanelState();
}

class _LiquidGlassPanelState extends State<LiquidGlassPanel> {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    if (widget.shader == null) _load();
  }

  Future<void> _load() async {
    try {
      final programFuture = loadLiquidGlassProgram();
      final placeholderFuture = ensureSamplerPlaceholder();
      final program = await programFuture;
      await placeholderFuture;
      if (!mounted) return;
      setState(() => _shader = program.fragmentShader());
    } catch (e) {
      debugPrint('[liquid_droplet_glass] panel shader load failed: $e');
    }
  }

  @override
  void didUpdateWidget(covariant LiquidGlassPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shader != null && widget.shader == null && _shader == null) {
      _load();
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final transient = widget.skipLiveBlur || widget.transientStaticMode;
    final background = RepaintBoundary(
      child: LiquidGlassRenderBox(
        shader: widget.shader ?? _shader,
        radius: widget.radius,
        refract: widget.refract,
        chroma: widget.chroma,
        blurSigma: widget.blurSigma,
        backgroundColor: widget.backgroundColor,
        specular: widget.specular,
        edgeAmount: widget.edgeAmount,
        saturation: widget.saturation,
        depthEffect: widget.depthEffect,
        dropletLens: widget.dropletLens,
        chromeSnapshot: widget.chromeSnapshot,
        chromeSnapshotIsRegion:
            widget.chromeSnapshotIsRegion || widget.snapshotRegion != null,
        chromeSnapshotRegion: widget.snapshotRegion,
        chromeSnapshotDpr: widget.snapshotDpr,
        snapshotBlend: widget.snapshotBlend,
        snapshotImage: widget.snapshotImage,
        snapshotOriginPx: widget.snapshotOriginPx,
        snapshotExtentPx: widget.snapshotExtentPx,
        bootBlend: widget.bootBlend,
        skipBlur: transient,
        skipLiveShader: transient,
        freshBackdrop: widget.forceFreshBackdrop,
        solidOnly: widget.solidOnly,
        preferDirectFrame: widget.preferDirectFrame,
        directFrameImage: widget.directFrameImage,
        directFrameRegion: widget.directFrameRegion,
        directFrameDpr: widget.directFrameDpr,
        freezeUnregisteredOrigin: widget.freezeUnregisteredOrigin,
        useChromeFrame: widget.useChromeFrame,
        scrollOffset: widget.scrollOffset,
        scrollOffsetOf: widget.scrollOffsetOf,
        staticOriginOf: widget.staticOriginOf,
        onBoxAttached: widget.onBoxAttached,
        onBoxDetached: widget.onBoxDetached,
        repaintListenable: widget.repaintListenable,
      ),
    );
    final child = widget.child;
    return Stack(
      fit: StackFit.loose,
      children: [
        Positioned.fill(child: background),
        if (child != null)
          ClipPath(
            clipper: _PanelSquircleClipper(widget.radius),
            child: child,
          ),
      ],
    );
  }
}

class _PanelSquircleClipper extends CustomClipper<Path> {
  _PanelSquircleClipper(this.radius);

  final double radius;

  @override
  Path getClip(Size size) =>
      liquidGlassSquirclePath(Offset.zero & size, radius);

  @override
  bool shouldReclip(_PanelSquircleClipper old) => old.radius != radius;
}
