import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'droplet_ambience.dart';
import 'droplet_texture.dart';
import 'liquid_glass_program.dart';
import 'liquid_glass_render_box.dart';

export 'liquid_glass_program.dart' show liquidGlassOverrideProgramFuture;

/// 液态玻璃面（公共渲染基元）：在支持 `ImageFilter.shader`（Impeller）的环境
/// 下挂载公开库统一底层 `RenderLiquidGlass`；水滴模式（`droplet: true`）与
/// 非水滴 chrome/mini 条模式共用同一 RenderObject 与同一 fragment shader。
///
/// 非 Impeller / shader 加载失败 / degraded 环境回退单层 `BackdropFilter`
/// 磨砂 + tint（不抛未捕获异常）。无常驻 AnimationController/Ticker：通过
/// `DropletAmbience.scrollTick` 触发 RenderObject 按需 markNeedsPaint，并受
/// `TickerMode` 开关门控。
class LiquidGlassSurface extends StatefulWidget {
  const LiquidGlassSurface({
    super.key,
    required this.radius,
    required this.refract,
    required this.chroma,
    required this.blurSigma,
    required this.backgroundColor,
    required this.specular,
    required this.edgeAmount,
    required this.saturation,
    this.depthEffect = 0.0,
    this.degraded = false,
    this.droplet = false,
    this.dropletDepth = 0.0,
    this.dropletBand = 0.0,
    this.dropletRefract = 0.0,
    this.dropletChroma = 0.0,
    this.dropletGapBand = 0.0,
    this.tintInvert = false,
    this.barTop = 0.0,
    this.barBottom = 0.0,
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
    required this.child,
  });

  final double radius;
  final double refract;
  final double chroma;
  final double blurSigma;
  final Color backgroundColor;
  final double specular;
  final double edgeAmount;
  final double saturation;
  final double depthEffect;
  final bool degraded;
  final bool droplet;
  final bool tintInvert;
  final double barTop;
  final double barBottom;
  final double dropletDepth;
  final double dropletBand;
  final double dropletRefract;
  final double dropletChroma;
  final double dropletGapBand;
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
  final Widget child;

  @override
  State<LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

class _LiquidGlassSurfaceState extends State<LiquidGlassSurface> {
  ui.FragmentShader? _shader;
  bool _shaderFilterUsable = ui.ImageFilter.isShaderFilterSupported;
  bool _tickerOn = true;
  ui.ImageFilter? _fallbackBlur;
  double _fallbackBlurSigma = -1;

  @override
  void initState() {
    super.initState();
    ensureSamplerPlaceholder();
    _loadShader();
  }

  Future<void> _loadShader() async {
    try {
      final programFuture = loadLiquidGlassProgram();
      final placeholderFuture = ensureSamplerPlaceholder();
      final program = await programFuture;
      await placeholderFuture;
      if (!mounted) return;
      final shader = program.fragmentShader();
      final placeholder = samplerPlaceholder;
      var usable =
          ui.ImageFilter.isShaderFilterSupported && placeholder != null;
      if (placeholder != null && usable) {
        try {
          shader.setImageSampler(1, placeholder);
          shader.setImageSampler(2, placeholder);
          try {
            shader.setImageSampler(3, placeholder);
          } catch (_) {}
          // 仅构造一次探测能力；实际每帧绘制复用 RenderObject 内缓存的 filter。
          ui.ImageFilter.shader(shader);
        } catch (_) {
          usable = false;
        }
      }
      setState(() {
        _shader = usable ? shader : null;
        _shaderFilterUsable = usable;
      });
      if (!usable) shader.dispose();
    } catch (e) {
      debugPrint('[liquid_droplet_glass] shader load failed: $e');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerOn = TickerMode.valuesOf(context).enabled;
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  ui.ImageFilter _fallbackFilter(double sigma) {
    final key = math.max(0.0, sigma);
    if (_fallbackBlur != null && _fallbackBlurSigma == key)
      return _fallbackBlur!;
    _fallbackBlurSigma = key;
    return _fallbackBlur = ui.ImageFilter.blur(sigmaX: key, sigmaY: key);
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (widget.degraded ||
        shader == null ||
        !_shaderFilterUsable ||
        samplerPlaceholder == null) {
      // 非 shader 环境的磨砂兜底保留单个 BackdropFilter 节点（与旧版一致）。
      return ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: BackdropFilter(
          filter: _fallbackFilter(widget.blurSigma),
          child: ColoredBox(
            color: widget.backgroundColor,
            child: widget.child,
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: LiquidGlassRenderBox(
                shader: shader,
                radius: widget.radius,
                refract: widget.refract,
                chroma: widget.chroma,
                blurSigma: widget.blurSigma,
                backgroundColor: widget.backgroundColor,
                specular: widget.specular,
                edgeAmount: widget.edgeAmount,
                saturation: widget.saturation,
                depthEffect: widget.depthEffect,
                droplet: widget.droplet,
                dropletDepth: widget.dropletDepth,
                dropletBand: widget.dropletBand,
                dropletRefract: widget.dropletRefract,
                dropletChroma: widget.dropletChroma,
                dropletGapBand: widget.dropletGapBand,
                tintInvert: widget.tintInvert,
                barTop: widget.barTop,
                barBottom: widget.barBottom,
                iconImage: widget.iconImage,
                iconOrigin: widget.iconOrigin,
                iconSize: widget.iconSize,
                iconAccent: widget.iconAccent,
                pageImage: widget.pageImage,
                pageOrigin: widget.pageOrigin,
                pageSize: widget.pageSize,
                screenRect: widget.screenRect,
                snapshotImage: widget.snapshotImage,
                snapshotOriginPx: widget.snapshotOriginPx,
                snapshotExtentPx: widget.snapshotExtentPx,
                scrollOffset: DropletAmbience.scrollOffset.value,
                scrollOffsetOf: () => DropletAmbience.scrollOffset.value,
                repaintListenable:
                    _tickerOn ? DropletAmbience.scrollTick : null,
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

/// 水滴透镜默认 tint：深色玻璃底=白 ~9%，浅色=白 0.40 提亮。
Color dropletGlassTint(bool isDark) => isDark
    ? Color.fromARGB((0.09 * 255).round(), 0xFF, 0xFF, 0xFF)
    : Color.fromARGB((0.40 * 255).round(), 0xFF, 0xFF, 0xFF);
