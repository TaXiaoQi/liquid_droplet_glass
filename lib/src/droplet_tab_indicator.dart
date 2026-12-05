import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'dart:ui' as ui;

import 'droplet_content_capture.dart';
import 'droplet_lens.dart';
import 'droplet_live_surface.dart';
import 'droplet_texture.dart';

/// 液态玻璃 tab 水滴指示器：位置由 [TabController] 动画驱动（点按/
/// TabBarView 滑动均连续跟随），动画速度驱动横向拉伸+纵向压扁（水滴
/// 拖拽形变），静止后弹簧回弹。位置弹簧 420/25.4，形变弹簧 620/22.9、
/// 拉伸 0.40、纵向补偿 0.54。拖动换页：按下后位置直跟手指，松手吸附
/// 最近档并回弹（甩动速度方向取下一档）。
///
/// 渲染走 [LiquidDropletLens]：透镜全表面放大 + 边带折射 + 色散 +
/// 捕获标签纹理 1:1 合成 + tint 动态反色 + rim 高光。
///
/// 用法：叠在 TabBar 之上（Stack 的 Positioned.fill），并把 TabBar 的
/// 自带 indicator 置透明（[DropletTabBarPill] 已替你做好全部接线）。
class LiquidDropletTabIndicator extends StatefulWidget {
  const LiquidDropletTabIndicator({
    super.key,
    required this.controller,
    required this.barHeight,
    this.contentCaptureKey,
    this.dropletRectOut,
    this.accentColor,
  });

  final TabController controller;

  final double barHeight;

  /// 包住 TabBar 内容的 RepaintBoundary 键：提供时做内容捕获（标签
  /// 纹理 1:1 合成进透镜），null 则透镜只折射玻璃面
  final GlobalKey? contentCaptureKey;

  /// 水滴胶囊矩形逐帧输出（本地坐标，供 [DropletHoleClip] 消费）
  final ValueNotifier<Rect?>? dropletRectOut;

  /// 透镜内标签 accent 重着色；null 取 Theme primary
  final Color? accentColor;

  @override
  State<LiquidDropletTabIndicator> createState() =>
      _LiquidDropletTabIndicatorState();
}

class _LiquidDropletTabIndicatorState extends State<LiquidDropletTabIndicator>
    with SingleTickerProviderStateMixin {
  Ticker? _tickerC;
  Ticker get _ticker => _tickerC ??= createTicker(_onTick);
  Duration _lastFrame = Duration.zero;

  double _pos = 0;
  double _posSpd = 0;
  double _sx = 0, _sxSpd = 0;
  double _sy = 0, _sySpd = 0;
  double _animV = 0;
  double _animVel = 0;
  double? _lastAnimT;
  double? _lastAnimV;
  int _framesSinceAnim = 0;
  bool _dragActive = false;
  double _dragPos = 0;
  double _dragVel = 0;
  int? _lastDragMs;
  double _tabW = 1;

  bool _pressTarget = false;
  double _press = 0;

  DropletContentCapture? _cap;
  GlobalKey? _capKey;

  @override
  void initState() {
    super.initState();
    ensureSamplerPlaceholder();
    _animV = widget.controller.animation!.value;
    _pos = _animV;
    widget.controller.animation!.addListener(_onAnim);
  }

  @override
  void didUpdateWidget(covariant LiquidDropletTabIndicator old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.animation!.removeListener(_onAnim);
      _animV = widget.controller.animation!.value;
      _pos = _animV;
      _posSpd = _animVel = 0;
      _lastAnimT = _lastAnimV = null;
      widget.controller.animation!.addListener(_onAnim);
    }
  }

  @override
  void dispose() {
    widget.controller.animation!.removeListener(_onAnim);
    _tickerC?.dispose();
    _cap?.dispose();
    super.dispose();
  }

  void _onAnim() {
    final v = widget.controller.animation!.value;
    final now = DateTime.now().microsecondsSinceEpoch / 1e6;
    if (_lastAnimT != null && _lastAnimV != null) {
      final dt = (now - _lastAnimT!).clamp(0.001, 0.05);
      _animVel = (v - _lastAnimV!) / dt;
    }
    _lastAnimT = now;
    _lastAnimV = v;
    _animV = v;
    _framesSinceAnim = 0;
    if (!_ticker.isActive) {
      _lastFrame = Duration.zero;
      _ticker.start();
    }
  }

  void _onDragStart(DragStartDetails d) {
    if (widget.controller.length < 2) return;
    _dragActive = true;
    _dragPos = widget.controller.index.toDouble();
    _dragVel = 0;
    _posSpd = 0;
    _lastDragMs = DateTime.now().millisecondsSinceEpoch;
    if (!_ticker.isActive) {
      _lastFrame = Duration.zero;
      _ticker.start();
    }
    setState(() {});
  }

  void _onDragUpdate(DragUpdateDetails d) {
    if (!_dragActive || d.primaryDelta == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final dt = ((now - (_lastDragMs ?? now - 16)) / 1000.0).clamp(0.004, 0.05);
    _lastDragMs = now;
    final n = widget.controller.length;
    final next = (_dragPos + d.primaryDelta! / _tabW).clamp(
      0.0,
      (n - 1).toDouble(),
    );
    _dragVel = _dragVel * 0.6 + ((next - _dragPos) / dt) * 0.4;
    _dragPos = next;
    setState(() {});
  }

  void _onDragEnd(DragEndDetails d) {
    if (!_dragActive) return;
    _dragActive = false;
    final n = widget.controller.length;
    var target = _dragPos.round();
    if (_dragVel.abs() > 0.5) {
      target = _dragVel > 0 ? _dragPos.ceil() : _dragPos.floor();
    }
    target = target.clamp(0, n - 1);
    _animVel = _dragVel.clamp(-4.0, 4.0);
    _dragVel = 0;
    _lastDragMs = null;
    widget.controller.animateTo(target);
    if (!_ticker.isActive) {
      _lastFrame = Duration.zero;
      _ticker.start();
    }
    setState(() {});
  }

  void _onTick(Duration elapsed) {
    final rawDt = (elapsed - _lastFrame).inMicroseconds / 1e6;
    _lastFrame = elapsed;
    final dt = (rawDt <= 0 || rawDt > 0.05) ? 0.016 : rawDt;

    _framesSinceAnim++;
    if (_framesSinceAnim > 2) _animVel = 0;

    final pt = _pressTarget ? 1.0 : 0.0;
    _press += (pt - _press) * (1.0 - math.exp(-dt * 14));

    final vel = _dragActive ? _dragVel : _animVel;
    if (_dragActive) {
      _pos = _dragPos;
      _posSpd = 0;
    } else {
      _posSpd += ((_animV - _pos) * 420 - _posSpd * 25.4) * dt;
      _pos += _posSpd * dt;
    }

    const defX = 0.40, compY = 0.54;
    final vn = (vel.abs() / 4.0).clamp(0.0, 1.0);
    _sxSpd += ((vn * defX - _sx) * 620 - _sxSpd * 22.9) * dt;
    _sx += _sxSpd * dt;
    _sySpd += ((-vn * defX * compY - _sy) * 620 - _sySpd * 22.9) * dt;
    _sy += _sySpd * dt;

    final settled = !_dragActive &&
        _animVel == 0 &&
        (_animV - _pos).abs() < 0.002 &&
        _posSpd.abs() < 0.001 &&
        _sx.abs() < 0.002 &&
        _sxSpd.abs() < 0.001 &&
        _sy.abs() < 0.002 &&
        _sySpd.abs() < 0.001 &&
        (_pressTarget ? _press > 0.985 : _press < 0.015);
    if (settled) {
      _pos = _animV;
      _posSpd = _sx = _sxSpd = _sy = _sySpd = 0;
      _press = pt;
      _ticker.stop();
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // translucent 命中：点击归底层 TabBar，横向拖动归水滴。Listener 抓
    // 按压胀大
    return Listener(
      onPointerDown: (_) {
        _pressTarget = true;
        if (!_ticker.isActive) {
          _lastFrame = Duration.zero;
          _ticker.start();
        }
        setState(() {});
      },
      onPointerUp: (_) {
        _pressTarget = false;
        if (!_ticker.isActive) {
          _lastFrame = Duration.zero;
          _ticker.start();
        }
        setState(() {});
      },
      onPointerCancel: (_) {
        _pressTarget = false;
        if (!_ticker.isActive) {
          _lastFrame = Duration.zero;
          _ticker.start();
        }
        setState(() {});
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: _onDragStart,
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: _onDragEnd,
        child: LayoutBuilder(builder: (context, constraints) {
          final tabCount = widget.controller.length.clamp(1, 999);
          final tabW = constraints.maxWidth / tabCount;
          _tabW = tabW;
          final dropH = (widget.barHeight * 0.8).clamp(28.0, 44.0);
          final sx = 1 + _sx;
          final sy = 1 + _sy;
          // 按压胀大：横向 ×(1+0.39p)、纵向鼓出补偿 ×1.35，纵向钳到
          // pill 高防硬裁边
          final k = 1 + _press * 0.39;
          final hFactor = math.min(
            1 + _press * 0.39 * 1.35,
            widget.barHeight / dropH,
          );
          final w = (tabW - 8) * k;
          final h = dropH * hFactor;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          // 液态透镜参数：depth = 按压 + 速度分量 mf；band 10→30dp 随
          // 按压；refract 14/56×1.25 恒定全强度
          final velPx = (_dragActive ? _dragVel : _animVel).abs() * tabW;
          final dragMf =
              velPx > 45 ? ((velPx - 45) / 1400).clamp(0.0, 1.0) : 0.0;
          final mf = math.max(_press, dragMf);
          final tex = _cap?.texture;
          final barRect = tex?.rect;
          final capKey = widget.contentCaptureKey;
          if (capKey != null) {
            if (!identical(_capKey, capKey)) {
              _capKey = capKey;
              _cap?.dispose();
              _cap = DropletContentCapture(captureKey: capKey);
            }
            _cap!.schedule(context: context, busy: _pressTarget || _dragActive);
          }
          final out = widget.dropletRectOut;
          if (out != null) {
            final left = _pos * tabW + 4 - (w - (tabW - 8)) / 2;
            final top = (constraints.maxHeight - h) / 2;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              final r = Rect.fromLTWH(left, top, w, h);
              if (out.value != r) out.value = r;
            });
          }
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: _pos * tabW + 4 - (w - (tabW - 8)) / 2,
                top: (constraints.maxHeight - h) / 2,
                width: w,
                height: h,
                child: IgnorePointer(
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.diagonal3Values(sx, sy, 1)
                      ..setEntry(
                          0,
                          1,
                          (_dragActive ? _dragVel : _animVel).sign *
                              _sx *
                              0.15),
                    child: LiquidDropletLens(
                      radius: h / 2,
                      press: _press.clamp(0.0, 1.0),
                      depth: mf,
                      band: dropH * (10.0 + 20.0 * mf) / 56.0,
                      refract: dropH * 14.0 / 56.0 * 1.25,
                      chroma: 0.5,
                      isDark: isDark,
                      iconImage: tex?.image,
                      iconOrigin: tex?.rect.topLeft ?? Offset.zero,
                      iconSize: tex?.rect.size ?? Size.zero,
                      iconAccent: widget.accentColor ??
                          Theme.of(context).colorScheme.primary,
                      barTop: barRect == null ? 0 : barRect.top + 4,
                      barBottom: barRect == null ? 0 : barRect.bottom - 4,
                      gapBand: barRect == null
                          ? 0
                          : math.max(0.0, h / 2 - barRect.height / 2),
                    ),
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

/// 开箱即用组合件：玻璃胶囊 + [TabBar]（自带指示块置透明、RepaintBoundary
/// 包裹供捕获、胶囊孔裁剪）+ [LiquidDropletTabIndicator] 水滴层。
///
/// ```dart
/// DropletTabBarPill(
///   controller: _tabController,
///   tabs: const [Tab(text: 'A'), Tab(text: 'B')],
/// )
/// ```
class DropletTabBarPill extends StatefulWidget {
  const DropletTabBarPill({
    super.key,
    required this.controller,
    required this.tabs,
    this.height = 48,
    this.accentColor,
    this.blurSigma = 10,
    this.fill,
  });

  final TabController controller;
  final List<Widget> tabs;
  final double height;
  final Color? accentColor;

  /// 玻璃胶囊底 blur 强度
  final double blurSigma;

  /// 玻璃胶囊底色；null 按 [dropletGlassTint] 深浅自适应
  final Color? fill;

  @override
  State<DropletTabBarPill> createState() => _DropletTabBarPillState();
}

class _DropletTabBarPillState extends State<DropletTabBarPill>
    with SingleTickerProviderStateMixin {
  final GlobalKey _contentKey = GlobalKey();
  final ValueNotifier<Rect?> _dropletRect = ValueNotifier(null);

  @override
  void initState() {
    super.initState();
    ensureSamplerPlaceholder();
  }

  @override
  void dispose() {
    _dropletRect.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = widget.fill ?? dropletGlassTint(isDark);
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.height / 2),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: widget.blurSigma,
          sigmaY: widget.blurSigma,
        ),
        child: Container(
          color: fill,
          height: widget.height,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          child: Stack(
            children: [
              DropletHoleClip(
                rect: _dropletRect,
                child: RepaintBoundary(
                  key: _contentKey,
                  child: Theme(
                    data: Theme.of(context).copyWith(
                      tabBarTheme: TabBarThemeData(
                        dividerColor: Colors.transparent,
                        indicator: const BoxDecoration(),
                        indicatorSize: TabBarIndicatorSize.tab,
                        overlayColor:
                            const WidgetStatePropertyAll(Colors.transparent),
                        labelPadding:
                            const EdgeInsets.symmetric(horizontal: 8),
                      ),
                    ),
                    child: TabBar(
                      controller: widget.controller,
                      tabs: widget.tabs,
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: LiquidDropletTabIndicator(
                  controller: widget.controller,
                  barHeight: widget.height,
                  contentCaptureKey: _contentKey,
                  dropletRectOut: _dropletRect,
                  accentColor: widget.accentColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
