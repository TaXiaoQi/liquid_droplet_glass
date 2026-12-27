import 'package:flutter/rendering.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'droplet_texture.dart';
import 'liquid_glass_types.dart';

/// 公开库唯一的液态玻璃底层 RenderObject：同时支撑通用面板（面板折射/色散/
/// 水滴透镜嵌套/缓存帧交叉淡变/快照非 backdrop）与水滴透镜模式。
/// 不 import、不监听任何宿主业务单例；所有环境信号均通过纯参数/回调传入。
class RenderLiquidGlass extends RenderBox {
  RenderLiquidGlass({
    ui.FragmentShader? shader,
    double radius = 28,
    double refract = 0,
    double chroma = 0,
    double blurSigma = 0,
    Color backgroundColor = const Color(0x18FFFFFF),
    double specular = 0,
    double edgeAmount = 0,
    double saturation = 1.0,
    double depthEffect = 0.0,
    GlassDropletLens? dropletLens,
    bool droplet = false,
    double dropletDepth = 0,
    double dropletBand = 0,
    double dropletRefract = 0,
    double dropletChroma = 0,
    double dropletGapBand = 0,
    bool tintInvert = false,
    double barTop = 0,
    double barBottom = 0,
    ui.Image? iconImage,
    Offset iconOrigin = Offset.zero,
    Size iconSize = Size.zero,
    Color iconAccent = const Color(0x00000000),
    ui.Image? pageImage,
    Offset pageOrigin = Offset.zero,
    Size pageSize = Size.zero,
    Rect? screenRect,
    ui.Image? snapshotImage,
    Offset snapshotOriginPx = Offset.zero,
    Size snapshotExtentPx = Size.zero,
    ui.Image? chromeSnapshot,
    bool chromeSnapshotIsRegion = false,
    Rect? chromeSnapshotRegion,
    double chromeSnapshotDpr = 0,
    double snapshotBlend = 0,
    double bootBlend = 1.0,
    bool freshBackdrop = false,
    bool solidOnly = false,
    bool skipBlur = false,
    bool skipLiveShader = false,
    bool preferDirectFrame = false,
    ui.Image? directFrameImage,
    Rect? directFrameRegion,
    double directFrameDpr = 0,
    bool freezeUnregisteredOrigin = false,
    bool useChromeFrame = false,
    double dpr = 1,
    double viewDpr = 1,
    double scrollOffset = 0,
    double Function()? scrollOffsetOf,
    Offset? Function(RenderBox)? staticOriginOf,
    void Function(RenderBox)? onBoxAttached,
    void Function(RenderBox)? onBoxDetached,
    Listenable? repaintListenable,
  })  : _shader = shader,
        _radius = radius,
        _refract = refract,
        _chroma = chroma,
        _blurSigma = blurSigma,
        _backgroundColor = backgroundColor,
        _specular = specular,
        _edgeAmount = edgeAmount,
        _saturation = saturation,
        _depthEffect = depthEffect,
        _dropletLens = dropletLens,
        _droplet = droplet,
        _dropletDepth = dropletDepth,
        _dropletBand = dropletBand,
        _dropletRefract = dropletRefract,
        _dropletChroma = dropletChroma,
        _dropletGapBand = dropletGapBand,
        _tintInvert = tintInvert,
        _barTop = barTop,
        _barBottom = barBottom,
        _iconImage = iconImage,
        _iconOrigin = iconOrigin,
        _iconSize = iconSize,
        _iconAccent = iconAccent,
        _pageImage = pageImage,
        _pageOrigin = pageOrigin,
        _pageSize = pageSize,
        _screenRect = screenRect,
        _snapshotImage = snapshotImage,
        _snapshotOriginPx = snapshotOriginPx,
        _snapshotExtentPx = snapshotExtentPx,
        _chromeSnapshot = chromeSnapshot,
        _chromeSnapshotIsRegion = chromeSnapshotIsRegion,
        _chromeSnapshotRegion = chromeSnapshotRegion,
        _chromeSnapshotDpr = chromeSnapshotDpr,
        _snapshotBlend = snapshotBlend,
        _bootBlend = bootBlend,
        _freshBackdrop = freshBackdrop,
        _solidOnly = solidOnly,
        _skipBlur = skipBlur,
        _skipLiveShader = skipLiveShader,
        _preferDirectFrame = preferDirectFrame,
        _directFrameImage = directFrameImage,
        _directFrameRegion = directFrameRegion,
        _directFrameDpr = directFrameDpr,
        _freezeUnregisteredOrigin = freezeUnregisteredOrigin,
        _useChromeFrame = useChromeFrame,
        _devicePixelRatio = dpr,
        _viewDpr = viewDpr,
        _scrollOffset = scrollOffset,
        _scrollOffsetOf = scrollOffsetOf,
        _staticOriginOf = staticOriginOf,
        _onBoxAttached = onBoxAttached,
        _onBoxDetached = onBoxDetached,
        _repaintListenable = repaintListenable;

  ui.FragmentShader? _shader;
  ui.ImageFilter? _shaderFilter;
  ui.ImageFilter? _blurFilter;
  double _blurFilterSigma = -1;
  bool _shaderFilterBroken = false;
  bool _frameParity = false;
  DateTime _lastPaintAt = DateTime.fromMillisecondsSinceEpoch(0);

  // dart format off
  ui.FragmentShader? get shader => _shader;
  set shader(ui.FragmentShader? v) {
    if (identical(_shader, v)) return;
    _shader = v;
    _shaderFilter = null;
    _shaderFilterBroken = false;
    markNeedsPaint();
  }
  double _radius;
  double get radius => _radius;
  set radius(double v) { if (_radius != v) { _radius = v; markNeedsPaint(); } }
  double _refract;
  double get refract => _refract;
  set refract(double v) { if (_refract != v) { _refract = v; markNeedsPaint(); } }
  double _chroma;
  double get chroma => _chroma;
  set chroma(double v) { if (_chroma != v) { _chroma = v; markNeedsPaint(); } }
  double _blurSigma;
  double get blurSigma => _blurSigma;
  set blurSigma(double v) { if (_blurSigma != v) { _blurSigma = v; markNeedsPaint(); } }
  Color _backgroundColor;
  Color get backgroundColor => _backgroundColor;
  set backgroundColor(Color v) { if (_backgroundColor != v) { _backgroundColor = v; markNeedsPaint(); } }
  double _specular;
  double get specular => _specular;
  set specular(double v) { if (_specular != v) { _specular = v; markNeedsPaint(); } }
  double _edgeAmount;
  double get edgeAmount => _edgeAmount;
  set edgeAmount(double v) { if (_edgeAmount != v) { _edgeAmount = v; markNeedsPaint(); } }
  double _saturation;
  double get saturation => _saturation;
  set saturation(double v) { if (_saturation != v) { _saturation = v; markNeedsPaint(); } }
  double _depthEffect;
  double get depthEffect => _depthEffect;
  set depthEffect(double v) { if (_depthEffect != v) { _depthEffect = v; markNeedsPaint(); } }
  GlassDropletLens? _dropletLens;
  GlassDropletLens? get dropletLens => _dropletLens;
  set dropletLens(GlassDropletLens? v) { if (_dropletLens != v) { _dropletLens = v; markNeedsPaint(); } }
  bool _droplet;
  bool get droplet => _droplet;
  set droplet(bool v) { if (_droplet != v) { _droplet = v; markNeedsPaint(); } }
  double _dropletDepth;
  double get dropletDepth => _dropletDepth;
  set dropletDepth(double v) { if (_dropletDepth != v) { _dropletDepth = v; markNeedsPaint(); } }
  double _dropletBand;
  double get dropletBand => _dropletBand;
  set dropletBand(double v) { if (_dropletBand != v) { _dropletBand = v; markNeedsPaint(); } }
  double _dropletRefract;
  double get dropletRefract => _dropletRefract;
  set dropletRefract(double v) { if (_dropletRefract != v) { _dropletRefract = v; markNeedsPaint(); } }
  double _dropletChroma;
  double get dropletChroma => _dropletChroma;
  set dropletChroma(double v) { if (_dropletChroma != v) { _dropletChroma = v; markNeedsPaint(); } }
  double _dropletGapBand;
  double get dropletGapBand => _dropletGapBand;
  set dropletGapBand(double v) { if (_dropletGapBand != v) { _dropletGapBand = v; markNeedsPaint(); } }
  bool _tintInvert;
  bool get tintInvert => _tintInvert;
  set tintInvert(bool v) { if (_tintInvert != v) { _tintInvert = v; markNeedsPaint(); } }
  double _barTop;
  double get barTop => _barTop;
  set barTop(double v) { if (_barTop != v) { _barTop = v; markNeedsPaint(); } }
  double _barBottom;
  double get barBottom => _barBottom;
  set barBottom(double v) { if (_barBottom != v) { _barBottom = v; markNeedsPaint(); } }
  ui.Image? _iconImage;
  ui.Image? get iconImage => _iconImage;
  set iconImage(ui.Image? v) { if (!identical(_iconImage, v)) { _iconImage = v; markNeedsPaint(); } }
  Offset _iconOrigin;
  Offset get iconOrigin => _iconOrigin;
  set iconOrigin(Offset v) { if (_iconOrigin != v) { _iconOrigin = v; markNeedsPaint(); } }
  Size _iconSize;
  Size get iconSize => _iconSize;
  set iconSize(Size v) { if (_iconSize != v) { _iconSize = v; markNeedsPaint(); } }
  Color _iconAccent;
  Color get iconAccent => _iconAccent;
  set iconAccent(Color v) { if (_iconAccent != v) { _iconAccent = v; markNeedsPaint(); } }
  ui.Image? _pageImage;
  ui.Image? get pageImage => _pageImage;
  set pageImage(ui.Image? v) { if (!identical(_pageImage, v)) { _pageImage = v; markNeedsPaint(); } }
  Offset _pageOrigin;
  Offset get pageOrigin => _pageOrigin;
  set pageOrigin(Offset v) { if (_pageOrigin != v) { _pageOrigin = v; markNeedsPaint(); } }
  Size _pageSize;
  Size get pageSize => _pageSize;
  set pageSize(Size v) { if (_pageSize != v) { _pageSize = v; markNeedsPaint(); } }
  Rect? _screenRect;
  Rect? get screenRect => _screenRect;
  set screenRect(Rect? v) { if (_screenRect != v) { _screenRect = v; markNeedsPaint(); } }
  ui.Image? _snapshotImage;
  ui.Image? get snapshotImage => _snapshotImage;
  set snapshotImage(ui.Image? v) { if (!identical(_snapshotImage, v)) { _snapshotImage = v; markNeedsPaint(); } }
  Offset _snapshotOriginPx;
  Offset get snapshotOriginPx => _snapshotOriginPx;
  set snapshotOriginPx(Offset v) { if (_snapshotOriginPx != v) { _snapshotOriginPx = v; markNeedsPaint(); } }
  Size _snapshotExtentPx;
  Size get snapshotExtentPx => _snapshotExtentPx;
  set snapshotExtentPx(Size v) { if (_snapshotExtentPx != v) { _snapshotExtentPx = v; markNeedsPaint(); } }
  ui.Image? _chromeSnapshot;
  ui.Image? get chromeSnapshot => _chromeSnapshot;
  set chromeSnapshot(ui.Image? v) { if (!identical(_chromeSnapshot, v)) { _chromeSnapshot = v; markNeedsPaint(); } }
  bool _chromeSnapshotIsRegion;
  bool get chromeSnapshotIsRegion => _chromeSnapshotIsRegion;
  set chromeSnapshotIsRegion(bool v) { if (_chromeSnapshotIsRegion != v) { _chromeSnapshotIsRegion = v; markNeedsPaint(); } }
  Rect? _chromeSnapshotRegion;
  Rect? get chromeSnapshotRegion => _chromeSnapshotRegion;
  set chromeSnapshotRegion(Rect? v) { if (_chromeSnapshotRegion != v) { _chromeSnapshotRegion = v; markNeedsPaint(); } }
  double _chromeSnapshotDpr;
  double get chromeSnapshotDpr => _chromeSnapshotDpr;
  set chromeSnapshotDpr(double v) { if (_chromeSnapshotDpr != v) { _chromeSnapshotDpr = v; markNeedsPaint(); } }
  double _snapshotBlend;
  double get snapshotBlend => _snapshotBlend.clamp(0.0, 1.0);
  set snapshotBlend(double v) { final c = v.clamp(0.0, 1.0); if (_snapshotBlend != c) { _snapshotBlend = c; markNeedsPaint(); } }
  double _bootBlend;
  double get bootBlend => _bootBlend;
  set bootBlend(double v) { final c = v.clamp(0.0, 1.0); if (_bootBlend != c) { _bootBlend = c; markNeedsPaint(); } }
  bool _freshBackdrop;
  bool get freshBackdrop => _freshBackdrop;
  set freshBackdrop(bool v) { if (_freshBackdrop != v) { _freshBackdrop = v; markNeedsPaint(); } }
  bool _solidOnly;
  bool get solidOnly => _solidOnly;
  set solidOnly(bool v) { if (_solidOnly != v) { _solidOnly = v; markNeedsPaint(); } }
  bool _skipBlur;
  bool get skipBlur => _skipBlur;
  set skipBlur(bool v) { if (_skipBlur != v) { _skipBlur = v; markNeedsPaint(); } }
  bool _skipLiveShader;
  bool get skipLiveShader => _skipLiveShader;
  set skipLiveShader(bool v) { if (_skipLiveShader != v) { _skipLiveShader = v; markNeedsPaint(); } }
  bool _preferDirectFrame;
  bool get preferDirectFrame => _preferDirectFrame;
  set preferDirectFrame(bool v) { if (_preferDirectFrame != v) { _preferDirectFrame = v; markNeedsPaint(); } }
  ui.Image? _directFrameImage;
  ui.Image? get directFrameImage => _directFrameImage;
  set directFrameImage(ui.Image? v) { if (!identical(_directFrameImage, v)) { _directFrameImage = v; markNeedsPaint(); } }
  Rect? _directFrameRegion;
  Rect? get directFrameRegion => _directFrameRegion;
  set directFrameRegion(Rect? v) { if (_directFrameRegion != v) { _directFrameRegion = v; markNeedsPaint(); } }
  double _directFrameDpr;
  double get directFrameDpr => _directFrameDpr;
  set directFrameDpr(double v) { if (_directFrameDpr != v) { _directFrameDpr = v; markNeedsPaint(); } }
  bool _freezeUnregisteredOrigin;
  bool get freezeUnregisteredOrigin => _freezeUnregisteredOrigin;
  set freezeUnregisteredOrigin(bool v) { if (_freezeUnregisteredOrigin != v) { _freezeUnregisteredOrigin = v; markNeedsPaint(); } }
  bool _useChromeFrame;
  bool get useChromeFrame => _useChromeFrame;
  set useChromeFrame(bool v) {
    if (_useChromeFrame == v) return;
    _useChromeFrame = v;
    if (attached) {
      if (v)
        _onBoxAttached?.call(this);
      else
        _onBoxDetached?.call(this);
    }
    markNeedsPaint();
  }
  double _devicePixelRatio;
  double get devicePixelRatio => _devicePixelRatio;
  set devicePixelRatio(double v) { if (_devicePixelRatio != v) { _devicePixelRatio = v; markNeedsPaint(); } }
  double _viewDpr;
  double get viewDpr => _viewDpr;
  set viewDpr(double v) { if (_viewDpr != v) { _viewDpr = v; markNeedsPaint(); } }
  double _scrollOffset;
  double get scrollOffset => _scrollOffset;
  set scrollOffset(double v) { if (_scrollOffset != v) { _scrollOffset = v; markNeedsPaint(); } }
  double Function()? _scrollOffsetOf;
  double Function()? get scrollOffsetOf => _scrollOffsetOf;
  set scrollOffsetOf(double Function()? v) { _scrollOffsetOf = v; markNeedsPaint(); }
  Offset? Function(RenderBox)? _staticOriginOf;
  Offset? Function(RenderBox)? get staticOriginOf => _staticOriginOf;
  set staticOriginOf(Offset? Function(RenderBox)? v) { _staticOriginOf = v; markNeedsPaint(); }
  void Function(RenderBox)? _onBoxAttached;
  void Function(RenderBox)? _onBoxDetached;
  void Function(RenderBox)? get onBoxAttached => _onBoxAttached;
  set onBoxAttached(void Function(RenderBox)? v) { _onBoxAttached = v; }
  void Function(RenderBox)? get onBoxDetached => _onBoxDetached;
  set onBoxDetached(void Function(RenderBox)? v) { _onBoxDetached = v; }
  Listenable? _repaintListenable;
  Listenable? get repaintListenable => _repaintListenable;
  set repaintListenable(Listenable? v) {
    if (identical(_repaintListenable, v)) return;
    if (attached) _repaintListenable?.removeListener(_onRepaintSignal);
    _repaintListenable = v;
    if (attached) _repaintListenable?.addListener(_onRepaintSignal);
  }

  // dart format on

  /// 最近一次是否绘制了真实模糊层（供测试与诊断读取）。
  bool debugPaintedBlurLayer = false;

  bool get recentlyPainted =>
      DateTime.now().difference(_lastPaintAt) <
      const Duration(milliseconds: 400);

  @override
  bool get alwaysNeedsCompositing => true;

  final LayerHandle<BackdropFilterLayer> _blurHandle =
      LayerHandle<BackdropFilterLayer>();
  final LayerHandle<BackdropFilterLayer> _shaderHandle =
      LayerHandle<BackdropFilterLayer>();
  final LayerHandle<ImageFilterLayer> _snapShaderHandle =
      LayerHandle<ImageFilterLayer>();

  Size get _screenSize {
    final root = owner?.rootNode;
    if (root is RenderView) return root.size;
    return size;
  }

  static bool shouldPaintBlurLayer({
    required double blurSigma,
    required bool skipBlur,
    required bool solidOnly,
  }) =>
      !skipBlur && !solidOnly && blurSigma > 0.05;

  void _onRepaintSignal() {
    if (attached && recentlyPainted) markNeedsPaint();
  }

  @override
  void performLayout() {
    size = constraints.biggest;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    if (_useChromeFrame) _onBoxAttached?.call(this);
    _repaintListenable?.addListener(_onRepaintSignal);
  }

  @override
  void detach() {
    _repaintListenable?.removeListener(_onRepaintSignal);
    if (_useChromeFrame) _onBoxDetached?.call(this);
    super.detach();
  }

  ui.ImageFilter? _obtainShaderFilter(ui.Image placeholderOrTex) {
    final cached = _shaderFilter;
    if (cached != null && !_shaderFilterBroken) return cached;
    final s = _shader;
    if (s == null || _shaderFilterBroken) return null;
    try {
      // 先确保 sampler 1/2/3 全部绑定，再构造 ImageFilter.shader 通过引擎校验。
      s.setImageSampler(1, placeholderOrTex);
      s.setImageSampler(2, placeholderOrTex);
      try {
        s.setImageSampler(3, placeholderOrTex);
      } catch (_) {}
      return _shaderFilter = ui.ImageFilter.shader(s);
    } catch (_) {
      _shaderFilterBroken = true;
      _shaderFilter = null;
      return null;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.isEmpty) return;
    _lastPaintAt = DateTime.now();
    final direct = _directFrameImage;
    if (_preferDirectFrame &&
        liquidImageAlive(direct) &&
        _paintChromeCrop(context, offset, direct!,
            region: _directFrameRegion,
            frameDpr: _directFrameDpr > 0 ? _directFrameDpr : _viewDpr)) {
      debugPaintedBlurLayer = false;
      return;
    }
    final frozen = _chromeSnapshot;
    final fade = snapshotBlend;
    if (liquidImageAlive(frozen) && fade >= 0.999) {
      _paintFrozenOnly(context, offset, frozen!);
      debugPaintedBlurLayer = false;
      return;
    }
    _paintLive(context, offset,
        frozen: liquidImageAlive(frozen) ? frozen : null);
  }

  void _paintFrozenOnly(PaintingContext context, Offset offset, ui.Image img) {
    if (_chromeSnapshotIsRegion) {
      _paintChromeCrop(context, offset, img,
          region: _chromeSnapshotRegion,
          frameDpr: _chromeSnapshotDpr > 0 ? _chromeSnapshotDpr : _viewDpr);
      return;
    }
    final rect = offset & size;
    context.canvas.save();
    context.canvas.clipPath(
      liquidGlassSquirclePath(rect, _radius),
      doAntiAlias: true,
    );
    context.canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      rect,
      Paint()..filterQuality = FilterQuality.high,
    );
    context.canvas.restore();
  }

  bool _paintChromeCrop(
    PaintingContext context,
    Offset offset,
    ui.Image image, {
    double alpha = 1.0,
    Rect? region,
    required double frameDpr,
  }) {
    final staticOrigin = _staticOriginOf?.call(this);
    if (staticOrigin == null && _freezeUnregisteredOrigin) return false;
    final globalPos = (staticOrigin ?? localToGlobal(Offset.zero)) -
        (region?.topLeft ?? Offset.zero);
    final src = Rect.fromLTWH(
      globalPos.dx * frameDpr,
      globalPos.dy * frameDpr,
      size.width * _devicePixelRatio,
      size.height * _devicePixelRatio,
    );
    final imgRect =
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    final clipped = src.intersect(imgRect);
    if (clipped.isEmpty) return false;
    final d = _devicePixelRatio;
    final dst = Rect.fromLTWH(
      offset.dx + (clipped.left - src.left) / d,
      offset.dy + (clipped.top - src.top) / d,
      clipped.width / d,
      clipped.height / d,
    );
    context.canvas.save();
    context.canvas.clipPath(
      liquidGlassSquirclePath(offset & size, _radius),
      doAntiAlias: true,
    );
    context.canvas.drawImageRect(
      image,
      clipped,
      dst,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Colors.white.withValues(alpha: alpha),
    );
    context.canvas.restore();
    return true;
  }

  void _paintLive(PaintingContext context, Offset offset, {ui.Image? frozen}) {
    final shader = _shader;
    final fallbackTex = samplerPlaceholder ??
        (liquidImageAlive(_iconImage) ? _iconImage : null) ??
        (liquidImageAlive(_pageImage) ? _pageImage : null);
    final shaderFilter =
        fallbackTex != null ? _obtainShaderFilter(fallbackTex) : null;
    final filterReady =
        shader != null && shaderFilter != null && !_shaderFilterBroken;

    final shortest = math.min(size.width, size.height);
    final effRadius = math.min(_radius, shortest / 2);
    final dpr = _devicePixelRatio;
    final viewDpr = _viewDpr;
    final screen = _screenSize;
    final pos = localToGlobal(Offset.zero);
    final sr = _screenRect;
    final originX = (sr?.left ?? pos.dx) * viewDpr;
    final originY = (sr?.top ?? pos.dy) * viewDpr;
    final gw = (sr != null ? sr.width * viewDpr : size.width * dpr)
        .clamp(1.0, double.infinity);
    final gh = (sr != null ? sr.height * viewDpr : size.height * dpr)
        .clamp(1.0, double.infinity);
    final bg = _backgroundColor;
    final a = bg.a;
    final boot = bootBlend;

    // 先算快照模式：uSnapOn=1 时 shader 只采 sampler 3，不再物化实时 backdrop。
    final snapAlive = liquidImageAlive(_snapshotImage) && !_solidOnly;
    final snapshotActive = filterReady && snapAlive;
    final liveShaderOn = filterReady && !_skipLiveShader && !_solidOnly;

    final iconRaw = _dropletLens != null ? _dropletLens!.iconImage : _iconImage;
    final iconTex = liquidImageAlive(iconRaw) ? iconRaw : null;
    final iconOn =
        iconTex != null && ((_dropletLens?.iconSize ?? _iconSize).width > 0);
    final pageAlive = liquidImageAlive(_pageImage) && _pageSize.width > 0;
    ui.ImageFilter? activeShaderFilter;
    if (shader != null && fallbackTex != null) {
      final bindTex = fallbackTex;
      shader
        ..setFloat(0, screen.width * viewDpr)
        ..setFloat(1, screen.height * viewDpr)
        ..setFloat(2, _scrollOffsetOf?.call() ?? _scrollOffset)
        ..setFloat(3, math.min(_refract, shortest * 0.375) * dpr * boot)
        ..setFloat(4, _chroma)
        ..setFloat(5, _droplet ? 1.5 * viewDpr : 0.0)
        ..setFloat(6, bg.r * a * boot)
        ..setFloat(7, bg.g * a * boot)
        ..setFloat(8, bg.b * a * boot)
        ..setFloat(9, a * boot)
        ..setFloat(10, _specular * boot)
        ..setFloat(11, effRadius * dpr)
        ..setFloat(12, originX)
        ..setFloat(13, originY)
        ..setFloat(14, gw)
        ..setFloat(15, gh)
        ..setFloat(16, math.min(_edgeAmount, shortest * 0.42) * dpr * boot)
        ..setFloat(
            17, _droplet ? _saturation : 1.0 + (_saturation - 1.0) * boot)
        ..setFloat(18, _depthEffect * boot)
        ..setFloat(19, 0.0)
        ..setFloat(20, effRadius >= shortest / 2 - 0.5 ? 2.0 : 2.2);

      if (_dropletLens != null) {
        final l = _dropletLens!;
        shader
          ..setFloat(21, l.center.dx * viewDpr)
          ..setFloat(22, l.center.dy * viewDpr)
          ..setFloat(23, l.radius * viewDpr)
          ..setFloat(24, l.depth * boot)
          ..setFloat(25, l.band * viewDpr * boot)
          ..setFloat(26, l.refract * viewDpr * boot)
          ..setFloat(27, l.chroma)
          ..setFloat(28, iconOn ? 1.0 : 0.0)
          ..setFloat(29, l.iconOrigin.dx * viewDpr)
          ..setFloat(30, l.iconOrigin.dy * viewDpr)
          ..setFloat(31, l.iconSize.width * viewDpr)
          ..setFloat(32, l.iconSize.height * viewDpr)
          ..setFloat(33, 0.0)
          ..setFloat(34, 0.0)
          ..setFloat(35, 0.0);
        for (var i = 36; i <= 46; i++) shader.setFloat(i, 0.0);
      } else if (_droplet) {
        shader
          ..setFloat(21, originX + gw / 2)
          ..setFloat(22, originY + gh / 2)
          ..setFloat(23, math.min(gw, gh) / 2)
          ..setFloat(24, _dropletDepth)
          ..setFloat(25, _dropletBand * viewDpr)
          ..setFloat(26, _dropletRefract * viewDpr)
          ..setFloat(27, _dropletChroma)
          ..setFloat(28, iconOn ? 1.0 : 0.0)
          ..setFloat(29, _iconOrigin.dx * viewDpr)
          ..setFloat(30, _iconOrigin.dy * viewDpr)
          ..setFloat(31, _iconSize.width * viewDpr)
          ..setFloat(32, _iconSize.height * viewDpr)
          ..setFloat(33, _dropletGapBand * viewDpr)
          ..setFloat(34, gw / 2)
          ..setFloat(35, _tintInvert ? 1.0 : 0.0)
          ..setFloat(36, _barTop * viewDpr)
          ..setFloat(37, pageAlive ? 1.0 : 0.0)
          ..setFloat(38, _pageOrigin.dx * viewDpr)
          ..setFloat(39, _pageOrigin.dy * viewDpr)
          ..setFloat(40, _pageSize.width * viewDpr)
          ..setFloat(41, _pageSize.height * viewDpr)
          ..setFloat(42, _barBottom * viewDpr)
          ..setFloat(43, _iconAccent.r)
          ..setFloat(44, _iconAccent.g)
          ..setFloat(45, _iconAccent.b)
          ..setFloat(46, 0.0);
      } else {
        for (var i = 21; i <= 46; i++) shader.setFloat(i, 0.0);
      }

      try {
        shader
          ..setFloat(47, snapshotActive ? 1.0 : 0.0)
          ..setFloat(48, _snapshotOriginPx.dx)
          ..setFloat(49, _snapshotOriginPx.dy)
          ..setFloat(50, 0.0)
          ..setFloat(51, _snapshotExtentPx.width)
          ..setFloat(52, _snapshotExtentPx.height)
          ..setFloat(53, 0.0)
          ..setFloat(54, 0.0);
      } catch (_) {}
      shader.setImageSampler(1, iconTex ?? bindTex);
      shader.setImageSampler(2, (pageAlive ? _pageImage : null) ?? bindTex);
      try {
        shader.setImageSampler(3, snapshotActive ? _snapshotImage! : bindTex);
      } catch (_) {}

      activeShaderFilter = _shaderFilter;
    }
    final hasShaderLayer =
        (liveShaderOn || snapshotActive) && activeShaderFilter != null;

    final needBlur = shouldPaintBlurLayer(
        blurSigma: _blurSigma, skipBlur: _skipBlur, solidOnly: _solidOnly);
    debugPaintedBlurLayer = needBlur;
    BackdropFilterLayer? blurLayer;
    if (needBlur) {
      if (_blurFilter == null || _blurFilterSigma != _blurSigma) {
        _blurFilter = downscaledLiquidBlur(_blurSigma, 2);
        _blurFilterSigma = _blurSigma;
      }
      blurLayer = (_blurHandle.layer ?? BackdropFilterLayer())
        ..filter = _blurFilter!;
      _blurHandle.layer = blurLayer;
    } else {
      _blurHandle.layer = null;
    }

    ContainerLayer? shaderLayer;
    if (hasShaderLayer) {
      if (snapshotActive) {
        _shaderHandle.layer = null;
        final layer = _snapShaderHandle.layer ?? ImageFilterLayer();
        layer.imageFilter = activeShaderFilter;
        _snapShaderHandle.layer = layer;
        shaderLayer = layer;
      } else {
        _snapShaderHandle.layer = null;
        final layer = _shaderHandle.layer ?? BackdropFilterLayer();
        layer.filter = activeShaderFilter;
        _shaderHandle.layer = layer;
        shaderLayer = layer;
      }
    } else {
      _shaderHandle.layer = null;
      _snapShaderHandle.layer = null;
    }

    final skipBackdropBlur = _skipBlur || _solidOnly || _blurSigma <= 0.05;
    final flatTint = _solidOnly || (_skipLiveShader && !snapshotActive)
        ? 1.0
        : (skipBackdropBlur && !hasShaderLayer
            ? 1.0
            : (hasShaderLayer && !snapshotActive
                ? 1.0 - boot
                : (hasShaderLayer ? 0.0 : 1.0)));
    final clipPath = liquidGlassSquirclePath(Offset.zero & size, _radius);

    context.pushClipPath(needsCompositing, offset, Offset.zero & size, clipPath,
        (c, o) {
      if (_freshBackdrop) {
        _frameParity = !_frameParity;
        c.canvas.drawRect(
          o.translate(size.width / 2, size.height / 2) & const Size(1, 1),
          Paint()
            ..color = (_frameParity ? Colors.black : Colors.white)
                .withValues(alpha: 1 / 255),
        );
      }
      void paintTint(PaintingContext pc, Offset po) {
        if (flatTint > 0.001) {
          pc.canvas.drawRect(
            po & size,
            Paint()
              ..color = _backgroundColor.withValues(
                  alpha: _backgroundColor.a * flatTint),
          );
        }
      }

      if (blurLayer != null) {
        c.pushLayer(blurLayer, paintTint, o);
      } else {
        paintTint(c, o);
      }
      if (shaderLayer != null) c.pushLayer(shaderLayer, (pc, po) {}, o);
      if (frozen != null && _snapshotBlend > 0.001) {
        if (_chromeSnapshotIsRegion) {
          _paintChromeCrop(c, o, frozen,
              alpha: _snapshotBlend,
              region: _chromeSnapshotRegion,
              frameDpr: _chromeSnapshotDpr > 0 ? _chromeSnapshotDpr : _viewDpr);
        } else {
          c.canvas.drawImageRect(
            frozen,
            Rect.fromLTWH(
                0, 0, frozen.width.toDouble(), frozen.height.toDouble()),
            o & size,
            Paint()
              ..filterQuality = FilterQuality.high
              ..color = Colors.white.withValues(alpha: _snapshotBlend),
          );
        }
      }
    });
  }

  @override
  void dispose() {
    _blurHandle.layer = null;
    _shaderHandle.layer = null;
    _snapShaderHandle.layer = null;
    _blurFilter = null;
    _shaderFilter = null;
    super.dispose();
  }
}
