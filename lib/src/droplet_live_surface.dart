import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

import 'droplet_ambience.dart';
import 'droplet_texture.dart';

/// release 安全的纹理判活：`Image.debugDisposed` 仅 asserts 开启时可用，
/// release/profile 直接调用会抛 StateError；非 debug 模式按非空判活。
bool _imageAlive(ui.Image? image) =>
    image != null && (!kDebugMode || !image.debugDisposed);

/// 与主工程 cheapBackdropBlur 同构的低分辨率模糊：先在 1/d 尺寸纹理上
/// 做 sigma/d 高斯再放大回 d 倍，d=2 边缘平滑且模糊带宽减半。
ui.ImageFilter _downscaledBlur(double sigma, int downscale) {
  final d = downscale.toDouble();
  return ui.ImageFilter.compose(
    outer: ui.ImageFilter.matrix(Matrix4.diagonal3Values(d, d, 1).storage),
    inner: ui.ImageFilter.compose(
      outer: ui.ImageFilter.blur(sigmaX: sigma / d, sigmaY: sigma / d),
      inner: ui.ImageFilter.matrix(
        Matrix4.diagonal3Values(1 / d, 1 / d, 1).storage,
      ),
    ),
  );
}

/// 液态玻璃面（shader 宿主，公共渲染基元）：双层 BackdropFilter 架构 ——
/// 第一层 blur（普通 backdrop 预模糊），第二层 ImageFilter.shader 采样
/// backdrop 做折射/透镜/tint。`droplet: true` 时 shader 走水滴分支
///（全表面放大 + 边带折射 + 7 谱色散 + 图标纹理 1:1 合成 + tint 按
/// 折射内容亮度动态反色）。
///
/// 降级链：degraded（透明度<1 的 saveLayer 窗口）/ shader 加载失败 /
/// 引擎 isShaderFilterSupported=false → 普通 blur + tint 磨砂兜底。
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

  /// 磨砂降级（透明度<1 的 saveLayer 窗口内 shader 采样失效 → 黑底）
  final bool degraded;

  /// 水滴透镜开关：true 时透镜圆心/半径由实测面几何推导（surface 即
  /// 水滴包围圆）
  final bool droplet;

  /// 水滴面 tint 动态反色（shader 槽 35）：亮背景黑 10%/暗背景白 10%
  final bool tintInvert;

  /// 栏顶全局 y（逻辑 px，槽 36）：透镜「栏带判据」上缘
  final double barTop;

  /// 栏底全局 y（逻辑 px，槽 42）：透镜「栏带判据」下缘
  final double barBottom;

  final double dropletDepth;
  final double dropletBand;
  final double dropletRefract;
  final double dropletChroma;

  /// 色散外溢带：水滴超出栏缘的溢出量，彩虹只画缘外月牙带；0=无色散
  final double dropletGapBand;

  /// 栏内容捕获纹理（采样器 1）；null 时绑占位图（uIconOn=0）
  final ui.Image? iconImage;
  final Offset iconOrigin;
  final Size iconSize;
  final Color iconAccent;

  /// 页面原始内容捕获纹理（采样器 2）；null 时 uPageOn=0 走玻璃面分支
  final ui.Image? pageImage;
  final Offset pageOrigin;
  final Size pageSize;

  /// 屏幕坐标玻璃矩形直传（逻辑 px）：提供时跳过 localToGlobal 实测，
  /// 顶层 overlay 水滴的透镜 SDF 与裁剪逐帧严格同源（防快速移动月牙
  /// 残影）；null 时自测几何
  final Rect? screenRect;

  /// Chrome 缓存帧快照（采样器 3）：顶层水滴透镜的栏带折射源。顶层
  /// overlay 的实时 backdrop 采样在部分 Impeller 设备上不可靠（backdrop
  /// 未烘焙/嵌套采样读黑，真机实测：静息水滴栏带黑块、栏缘外正常）——
  /// 与 chrome 面「快照替代实时采样」同构，帧里烘的正是无图标栏面
  /// （真实图标已孔裁剪让位，由 compositeIcon 另行合成）。null = 不启用
  /// （uSnapOn=0 走实时 backdrop，mini 条壳路径等既有消费者不变）
  final ui.Image? snapshotImage;

  /// 快照源左上角（屏幕物理 px）：chrome 缓存帧为 chrome 面并集、内容
  /// 锚定并集左上角，须减去；全屏快照传 Offset.zero
  final Offset snapshotOriginPx;

  /// 快照源宽高（屏幕物理 px）：帧图尺寸 = 并集×dpr；宽高 ≤0 时 shader
  /// 回退 uSize 全屏口径（与既有转场快照消费者逐位等价）
  final Size snapshotExtentPx;

  final Widget child;

  @override
  State<LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

/// 宿主注入的 shader 程序加载源：部分 Flutter 栈（含 OHOS fork）对
/// `packages/` 键的 fromAsset 走 AssetManifest 校验并抛
/// "Payload does not have valid identifier"，宿主用自家已验证可加载的
/// 资产路径注入即可绕开；null（默认）用包内路径
Future<ui.FragmentProgram>? liquidGlassOverrideProgramFuture;

class _LiquidGlassSurfaceState extends State<LiquidGlassSurface>
    with SingleTickerProviderStateMixin {
  static Future<ui.FragmentProgram>? _programFuture;

  static bool _kCapabilityWarned = false;

  AnimationController? _tickC;
  AnimationController get _tick => _tickC ??= AnimationController(
        vsync: this,
        duration: const Duration(seconds: 8),
        value: 3.0,
      );

  /// 空闲冻结时长：无滚动/拖拽 240ms 后停 tick（仅保留极短几何过渡缓冲，
  /// 连续切页不再 100% 占空）
  static const _kIdleFreezeMs = 240;

  ui.FragmentShader? _shader;
  final GlobalKey _surfaceKey = GlobalKey();
  bool _tickerOn = true;
  double _lastWrittenScroll = 0;

  ui.ImageFilter? _cachedBlurFilter;
  double _cachedBlurSigma = -1;
  ui.ImageFilter? _cachedShaderFilter;
  bool _shaderFilterUsable = ui.ImageFilter.isShaderFilterSupported;

  ui.ImageFilter? _makeShaderFilter(ui.FragmentShader shader) {
    if (!_shaderFilterUsable) return null;
    try {
      return ui.ImageFilter.shader(shader);
    } catch (_) {
      // 非 Impeller 环境（如 Skia 单测运行时）构造失败：关闭本实例的
      // shader filter 路径并回退到普通模糊，避免后续 tick 反复抛异常。
      _shaderFilterUsable = false;
      _cachedShaderFilter = null;
      return null;
    }
  }

  double _glassDx = 0;
  double _glassDy = 0;
  double _glassW = 1;
  double _glassH = 1;

  @override
  void initState() {
    super.initState();
    _programFuture ??= liquidGlassOverrideProgramFuture ??
        ui.FragmentProgram.fromAsset(
          'packages/liquid_droplet_glass/shaders/xianyu_liquid.frag',
        );
    // shader 程序与占位采样图并行就绪后再绑定：占位图未就绪就绑定会抛
    // "missing a sampler uniform"，而先到先绑的旧写法在占位图晚到时直接
    // return 且永不重试 → shader 恒 null、永走磨砂降级（宿主未预热占位
    // 图时必踩），水滴整颗隐形只剩淡 tint
    Future.wait([_programFuture!, ensureSamplerPlaceholder()]).then((results) {
      if (!mounted) return;
      final p = results[0] as ui.FragmentProgram;
      final placeholder = samplerPlaceholder;
      if (placeholder == null) {
        debugPrint('[liquid_droplet_glass] placeholder still null after wait');
        return;
      }
      _shader = p.fragmentShader();
      _shader!.setImageSampler(1, placeholder);
      _shader!.setImageSampler(2, placeholder);
      // 采样器 3（uSnapTex，转场快照折射背板）：主工程 frag 已声明第 4 个
      // 采样器且经 liquidGlassOverrideProgramFuture 注入本包——引擎
      // ValidateImageFilter 要求索引 ≥1 的采样器全部已绑定，漏绑即每次
      // 构造 ImageFilter.shader 抛 "missing a sampler uniform"。此处先绑
      // 占位图满足校验；宿主传入 snapshotImage（chrome 缓存帧）后由
      // _writeUniforms 换绑真实快照。try/catch 兜住程序侧采样器数 <4 的
      // 注入情形（越界索引原生会抛）
      final snapInit = widget.snapshotImage;
      final snapInitAlive = _imageAlive(snapInit);
      try {
        _shader!.setImageSampler(3, snapInitAlive ? snapInit! : placeholder);
      } catch (_) {}
      _writeUniforms(_shader!);
      _lastWrittenScroll = DropletAmbience.scrollOffset.value;
      _cachedShaderFilter = _makeShaderFilter(_shader!);
      debugPrint('[liquid_droplet_glass] shader ready '
          '(shaderFilterSupported=${ui.ImageFilter.isShaderFilterSupported})');
      setState(() {});
    }).catchError((Object e) {
      debugPrint('[liquid_droplet_glass] shader load failed: $e');
    });
    ensureSamplerPlaceholder();
    _tick.addListener(_onTick);
    DropletAmbience.isDragging.addListener(_onDraggingChanged);
    DropletAmbience.scrollTick.addListener(_onScrollTick);
    _nudgeLive();
  }

  @override
  void didUpdateWidget(LiquidGlassSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 宿主每帧重建（长按放大/拖动）时同步重测玻璃几何并刷 uniforms：
    // 折射透镜矩形必须跟随水滴当前位置与尺寸
    final shader = _shader;
    if (shader != null) {
      _measureGeometry();
      _writeUniforms(shader);
      _lastWrittenScroll = DropletAmbience.scrollOffset.value;
      _cachedShaderFilter = _makeShaderFilter(shader);
    }
  }

  @override
  void dispose() {
    DropletAmbience.isDragging.removeListener(_onDraggingChanged);
    DropletAmbience.scrollTick.removeListener(_onScrollTick);
    _idleTimer?.cancel();
    _tickC
      ?..removeListener(_onTick)
      ..dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerOn = TickerMode.valuesOf(context).enabled;
    if (!_tickerOn && _tick.isAnimating) {
      _tick.stop();
      _idleTimer?.cancel();
    }
  }

  void _nudgeLive() {
    if (!mounted || !_tickerOn || DropletAmbience.isTransitioning.value) return;
    _tick.repeat();
    _idleTimer?.cancel();
    _idleTimer = Timer(const Duration(milliseconds: _kIdleFreezeMs), () {
      if (mounted) _tick.stop();
    });
  }

  Timer? _idleTimer;

  void _onDraggingChanged() {
    if (_tickerOn && DropletAmbience.isDragging.value) _nudgeLive();
  }

  void _onScrollTick() {
    if (!_tickerOn || DropletAmbience.isTransitioning.value) return;
    _nudgeLive();
  }

  void _onTick() {
    if (!mounted) return;
    if (!_tickerOn) {
      _tick.stop();
      return;
    }
    final oldDx = _glassDx;
    final oldDy = _glassDy;
    final oldW = _glassW;
    final oldH = _glassH;
    _measureGeometry();
    final geometryChanged = oldDx != _glassDx ||
        oldDy != _glassDy ||
        oldW != _glassW ||
        oldH != _glassH;
    final scrollChanged =
        DropletAmbience.scrollOffset.value != _lastWrittenScroll;
    // 几何与 uniform 输入未变且非拖拽时不再满帧重写 uniform + setState
    if (!geometryChanged &&
        !scrollChanged &&
        !DropletAmbience.isDragging.value) {
      return;
    }
    final shader = _shader;
    if (shader != null) {
      _writeUniforms(shader);
      _lastWrittenScroll = DropletAmbience.scrollOffset.value;
      _cachedShaderFilter = _makeShaderFilter(shader);
    }
    setState(() {});
  }

  void _measureGeometry() {
    final sr = widget.screenRect;
    if (sr != null) {
      final dpr = View.of(context).devicePixelRatio;
      _glassDx = sr.left * dpr;
      _glassDy = sr.top * dpr;
      _glassW = math.max(1.0, sr.width * dpr);
      _glassH = math.max(1.0, sr.height * dpr);
      return;
    }
    final ro = _surfaceKey.currentContext?.findRenderObject();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize) return;
    // 采样原点信真实视图 dpr（MediaQuery dpr 会被 UI 缩放覆盖）
    final dpr = View.of(context).devicePixelRatio;
    final global = ro.localToGlobal(Offset.zero);
    _glassDx = global.dx * dpr;
    _glassDy = global.dy * dpr;
    _glassW = math.max(1.0, ro.size.width * dpr);
    _glassH = math.max(1.0, ro.size.height * dpr);
  }

  void _writeUniforms(ui.FragmentShader shader) {
    final dpr = View.of(context).devicePixelRatio;
    final view = View.of(context);
    final bg = widget.backgroundColor;
    final a = bg.a;
    final minSide = math.min(_glassW, _glassH) / dpr;
    final effRadius = math.min(widget.radius, minSide / 2);
    shader
      ..setFloat(0, view.physicalSize.width)
      ..setFloat(1, view.physicalSize.height)
      ..setFloat(2, DropletAmbience.scrollOffset.value)
      ..setFloat(3, math.min(widget.refract, minSide * 0.375) * dpr)
      ..setFloat(4, widget.chroma)
      ..setFloat(5, 1.5 * dpr)
      ..setFloat(6, bg.r * a)
      ..setFloat(7, bg.g * a)
      ..setFloat(8, bg.b * a)
      ..setFloat(9, a)
      ..setFloat(10, widget.specular)
      ..setFloat(11, effRadius * dpr)
      ..setFloat(12, _glassDx)
      ..setFloat(13, _glassDy)
      ..setFloat(14, _glassW)
      ..setFloat(15, _glassH)
      ..setFloat(16, math.min(widget.edgeAmount, minSide * 0.42) * dpr)
      ..setFloat(17, widget.saturation)
      ..setFloat(18, widget.depthEffect)
      ..setFloat(19, _tick.value * 8.0)
      ..setFloat(20, effRadius >= minSide / 2 - 0.5 ? 2.0 : 2.2);
    if (widget.droplet) {
      // 释放竞态守卫：宿主替换纹理后旧图两帧延迟释放，但极端时序下
      // （换页高频替换/宿主 dispose 单帧清理）tick 可能仍持已释放引用
      // ——debug 下 setImageSampler 断言「Image has been disposed」（真
      // 机点击换页 toast：painting.dart 6490）。绑定点逐个校验，
      // disposed 视同缺纹理（uIconOn/uPageOn/uSnapOn 关门 + 占位图绑定）
      final iconTex = widget.iconImage;
      final iconAlive = _imageAlive(iconTex);
      final hasIcon = iconAlive && widget.iconSize.width > 0;
      shader
        ..setFloat(21, _glassDx + _glassW / 2)
        ..setFloat(22, _glassDy + _glassH / 2)
        // 胶囊水滴：纵向半径取短边一半，横向半长 = 宽一半
        ..setFloat(23, math.min(_glassW, _glassH) / 2)
        ..setFloat(34, _glassW / 2)
        ..setFloat(24, widget.dropletDepth)
        ..setFloat(25, widget.dropletBand * dpr)
        ..setFloat(26, widget.dropletRefract * dpr)
        ..setFloat(27, widget.dropletChroma)
        ..setFloat(33, widget.dropletGapBand * dpr)
        ..setFloat(28, hasIcon ? 1.0 : 0.0)
        ..setFloat(29, widget.iconOrigin.dx * dpr)
        ..setFloat(30, widget.iconOrigin.dy * dpr)
        ..setFloat(31, widget.iconSize.width * dpr)
        ..setFloat(32, widget.iconSize.height * dpr)
        ..setFloat(35, widget.tintInvert ? 1.0 : 0.0)
        ..setFloat(36, widget.barTop * dpr)
        ..setFloat(42, widget.barBottom * dpr)
        ..setFloat(43, widget.iconAccent.r)
        ..setFloat(44, widget.iconAccent.g)
        ..setFloat(45, widget.iconAccent.b);
      final pageTex = widget.pageImage;
      final pageAlive = _imageAlive(pageTex);
      final hasPage = pageAlive && widget.pageSize.width > 0;
      shader
        ..setFloat(37, hasPage ? 1.0 : 0.0)
        ..setFloat(38, widget.pageOrigin.dx * dpr)
        ..setFloat(39, widget.pageOrigin.dy * dpr)
        ..setFloat(40, widget.pageSize.width * dpr)
        ..setFloat(41, widget.pageSize.height * dpr);
      if (pageTex != null && pageAlive) {
        shader.setImageSampler(2, pageTex);
      } else {
        final placeholder = samplerPlaceholder;
        if (placeholder != null) shader.setImageSampler(2, placeholder);
      }
      if (iconTex != null && iconAlive) {
        shader.setImageSampler(1, iconTex);
      } else {
        final placeholder = samplerPlaceholder;
        if (placeholder != null) shader.setImageSampler(1, placeholder);
      }
      // 快照折射背板（chrome 缓存帧，槽 47-54 / uP11-uP12）：顶层水滴
      // 透镜的栏带基底改读定格帧——顶层 overlay 实时 backdrop 采样在
      // 部分 Impeller 设备上读黑（真机实测）。全屏快照消费者（主工程
      // 转场路径）不写 48-54，shader 侧回退 uSize 全屏口径逐位兼容。
      // setFloat 越界（程序侧 uniform 少于本写入）会抛，try/catch 兜住
      // 旧程序注入情形
      final snapTex = widget.snapshotImage;
      final snapAlive = _imageAlive(snapTex);
      try {
        shader
          ..setFloat(47, snapAlive ? 1.0 : 0.0)
          ..setFloat(48, widget.snapshotOriginPx.dx)
          ..setFloat(49, widget.snapshotOriginPx.dy)
          ..setFloat(50, 0.0)
          ..setFloat(51, widget.snapshotExtentPx.width)
          ..setFloat(52, widget.snapshotExtentPx.height)
          ..setFloat(53, 0.0)
          ..setFloat(54, 0.0);
      } catch (_) {}
      if (snapTex != null && snapAlive) {
        shader.setImageSampler(3, snapTex);
      } else {
        final placeholder = samplerPlaceholder;
        if (placeholder != null) {
          try {
            shader.setImageSampler(3, placeholder);
          } catch (_) {}
        }
      }
    } else {
      for (var i = 21; i <= 42; i++) {
        shader.setFloat(i, 0.0);
      }
      // 快照背板（非 droplet 实例，mini 条壳路径）：宿主传入 chrome 缓存
      // 帧裁剪条时启用 uSnapOn——本面是 blur+shader 双 BackdropFilter 嵌套
      // 结构，shader 层对嵌套 backdrop 的实时采样在本机 Impeller 上静息
      // 读黑（真机四轮实证），快照分支合成期零 backdrop 依赖免疫（顶层
      // 水滴透镜同构已真机验证）。裁剪条由宿主侧按本面 sigma 预模糊产出
      final snapTex = widget.snapshotImage;
      final snapAlive = _imageAlive(snapTex);
      try {
        shader
          ..setFloat(47, snapAlive ? 1.0 : 0.0)
          ..setFloat(48, widget.snapshotOriginPx.dx)
          ..setFloat(49, widget.snapshotOriginPx.dy)
          ..setFloat(50, 0.0)
          ..setFloat(51, widget.snapshotExtentPx.width)
          ..setFloat(52, widget.snapshotExtentPx.height)
          ..setFloat(53, 0.0)
          ..setFloat(54, 0.0);
      } catch (_) {}
      if (snapAlive && snapTex != null) {
        try {
          shader.setImageSampler(3, snapTex);
        } catch (_) {}
      } else {
        // 采样器 3 必须始终绑定有效非空纹理（快照释放/失效后回绑占位图，
        // 与 droplet 分支及宿主 backing 约定一致）
        final placeholder = samplerPlaceholder;
        if (placeholder != null) {
          try {
            shader.setImageSampler(3, placeholder);
          } catch (_) {}
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (widget.degraded ||
        shader == null ||
        !_shaderFilterUsable ||
        _cachedShaderFilter == null ||
        !ui.ImageFilter.isShaderFilterSupported) {
      if (!_kCapabilityWarned &&
          shader != null &&
          !ui.ImageFilter.isShaderFilterSupported) {
        _kCapabilityWarned = true;
        debugPrint('[liquid_droplet_glass] ImageFilter.shader unsupported, '
            'falling back to blur');
      }
      return ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
              sigmaX: widget.blurSigma, sigmaY: widget.blurSigma),
          child: ColoredBox(
            color: widget.backgroundColor,
            child: widget.child,
          ),
        ),
      );
    }
    return ClipRRect(
      key: _surfaceKey,
      borderRadius: BorderRadius.circular(widget.radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.blurSigma > 0.05)
            Positioned.fill(
              child: BackdropFilter(
                filter: _blurFilter(widget.blurSigma),
                child: const SizedBox.expand(),
              ),
            ),
          // uSnapOn=1（snapshotImage 有效）时 shader 的 tapRGB 全部改读
          // 采样器 3 的 uSnapTex、不读 uImage：换非 backdrop 的 ImageFiltered
          //（内部 ImageFilterLayer）避免物化实时背景；uSnapOn=0 水滴透镜
          // 仍保留真 BackdropFilter 保证实时背景折射
          Positioned.fill(
            child: _imageAlive(widget.snapshotImage)
                ? ImageFiltered(
                    imageFilter: _cachedShaderFilter!,
                    child: const SizedBox.expand(),
                  )
                : BackdropFilter(
                    filter: _cachedShaderFilter!,
                    child: const SizedBox.expand(),
                  ),
          ),
          widget.child,
        ],
      ),
    );
  }

  ui.ImageFilter _blurFilter(double sigma) {
    final cached = _cachedBlurFilter;
    if (cached != null && _cachedBlurSigma == sigma) return cached;
    final next = _downscaledBlur(sigma, 2);
    _cachedBlurFilter = next;
    _cachedBlurSigma = sigma;
    return next;
  }
}

/// 水滴透镜默认 tint：深色玻璃底=白 ~9%（iOS Liquid Glass tab bar fill
/// 取证等效量级），浅色=白 0.40 提亮。tintInvert=true 时 shader 会按
/// 折射内容亮度动态反色，此值仅作 shader 不可用时的兜底。
Color dropletGlassTint(bool isDark) => isDark
    ? Color.fromARGB((0.09 * 255).round(), 0xFF, 0xFF, 0xFF)
    : Color.fromARGB((0.40 * 255).round(), 0xFF, 0xFF, 0xFF);
