import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'dart:ui' as ui;

import 'droplet_content_capture.dart';
import 'droplet_edge_painter.dart';
import 'droplet_lens.dart';
import 'droplet_live_surface.dart' show dropletGlassTint;
import 'droplet_overlay.dart';
import 'droplet_press_tuning.dart';
import 'droplet_texture.dart';

/// 液态玻璃 tab 水滴指示器（全功能版）：位置由 [TabController] 动画驱动
///（点按/TabBarView 滑动均连续跟随），动画速度驱动横向拉伸+纵向压扁
///（水滴拖拽形变），静止后弹簧回弹。位置弹簧 420/25.4，形变弹簧 620/22.9、
/// 拉伸 0.40、纵向补偿 0.54。拖动换页：按下后位置直跟手指，松手吸附
/// 最近档并回弹（甩动速度方向取下一档）。
///
/// 渲染走 [LiquidDropletLens]：透镜全表面放大 + 边带折射 + 色散 +
/// 捕获标签纹理 1:1 合成 + tint 动态反色 + rim 高光。
///
/// 两种工作模式（按 [LiquidDropletTabIndicator.channel] 是否传入分派）：
/// - 简单模式（channel=null）：全部渲染在树内。按压/拖拽胀大被宿主
///   pill 高钳死（防硬裁边），适合快速试用的最小接线。
/// - 全功能模式（channel 非 null）：按压/拖拽液态期间逐帧把
///   [DropletOverlaySnapshot] 发布到通道，由应用顶层 [DropletOverlayHost]
///   渲染——水滴鼓出 pill 缘、覆盖并折射上方内容（底栏同一管线）；
///   落定后交还树内静息水滴（几何同配方，无缝衔接）。shader 不支持的
///   环境保持树内渲染（磨砂兜底）。dispose 帧末清通道防顶层残影。
///
/// 用法：叠在 TabBar 之上（Stack 的 Positioned.fill），并把 TabBar 的
/// 自带 indicator 置透明（[DropletTabBarPill] 已替你做好全部接线）。
class LiquidDropletTabIndicator extends StatefulWidget {
  const LiquidDropletTabIndicator({
    super.key,
    required this.controller,
    required this.barHeight,
    this.channel,
    this.contentCaptureKey,
    this.dropletRectOut,
    this.accentColor,
    this.captureSettleGate = Duration.zero,
    this.standaloneOverlay = false,
  });

  final TabController controller;

  final double barHeight;

  /// true = 每个指示器拥有独立顶层 Overlay 水滴宿主（内部 DropletOverlayHost
  /// + LiquidDropletLens，与悬浮底栏同一管线）：静息也挂顶层水滴并实时用
  /// compositeIcon 按水滴位置动态重上色标签，按压/拖拽同透镜连续放大。支持
  /// 同一页多个分段胶囊同时挂载而互不抢占通道；页面被覆盖/切后台自动隐藏。
  /// 需要把通道传给宿主孔裁剪（建议搭配 DropletHoleClipper(snapshot: channel.snapshot)）。
  final bool standaloneOverlay;

  /// 顶层水滴通道（全功能模式开关）：非 null 时按压/拖拽液态逐帧发布
  /// 快照+栏内容纹理，应用顶层 DropletOverlayHost 渲染放大水滴；null
  /// 时纯树内渲染（胀大被宿主 pill 高钳死）。应用侧通常传全局
  /// topTabDropletChannel 并在顶层挂 DropletOverlayHost(channel: 同通道)
  final DropletOverlayChannel? channel;

  /// 包住 TabBar 内容的 RepaintBoundary 键：提供时做内容捕获（标签
  /// 纹理 1:1 合成进透镜），null 则透镜只折射玻璃面
  final GlobalKey? contentCaptureKey;

  /// 水滴胶囊矩形逐帧输出（本地坐标，供 [DropletHoleClip] 消费）
  final ValueNotifier<Rect?>? dropletRectOut;

  /// 透镜内标签 accent 重着色；null 取 Theme primary
  final Color? accentColor;

  /// 内容捕获落定门（首捕等待期）：默认零门即刻落捕。栏内容有入场
  /// stagger/pop 类动画的宿主可传 2.5s 之类的门防烘焙放大帧
  final Duration captureSettleGate;

  @override
  State<LiquidDropletTabIndicator> createState() =>
      _LiquidDropletTabIndicatorState();
}

double flightBloomFor(double pos, double animV, double animVel) {
  if ((animV - pos).abs() < 0.004 && animVel.abs() < 0.05) return 0.0;
  return math.sin(math.pi * (pos - pos.floorToDouble())).abs().clamp(0.0, 1.0);
}

double dragMotionFraction(
    bool dragging, double dragVel, double animVel, double tabW) {
  final vel = dragging ? dragVel : animVel;
  return dropletVelocityMf(vel.abs() * tabW);
}

class _LiquidDropletTabIndicatorState extends State<LiquidDropletTabIndicator>
    with SingleTickerProviderStateMixin {
  Ticker? _tickerC;
  Ticker get _ticker => _tickerC ??= createTicker(_onTick);
  Duration _lastFrame = Duration.zero;

  // 渲染位置/速度:弹簧追 controller 动画值
  double _pos = 0;
  double _posSpd = 0;
  // 形变量与速度:横向拉伸、纵向压扁(负值)——库内形变弹簧
  // （620/22.9 配方在 DropletDeformSpring）
  final DropletDeformSpring _defX = DropletDeformSpring();
  final DropletDeformSpring _defY = DropletDeformSpring();
  // controller 动画值与帧间速度差分
  double _animV = 0;
  double _animVel = 0;
  double? _lastAnimT;
  double? _lastAnimV;
  // 距上次 controller 动画回调的帧数(>2 视为停帧,速度清零)
  int _framesSinceAnim = 0;
  // 拖动换页(底栏同款):按下后位置直跟手指,松手吸附最近档并回弹
  bool _dragActive = false;
  double _dragBase = 0;
  double _dragPos = 0;
  double _dragVel = 0;
  int? _lastDragMs;
  double _tabW = 1;

  // 按压胀大（底栏水滴同款）：按下渐强、松手弹回，指数逼近
  // ease-out 手感；驱动胶囊横向胀大 + 纵向鼓出 + 边带折射增强
  bool _pressTarget = false;
  double _press = 0;

  /// 栏内容捕获（DropletContentCapture 公共类，底栏同构）：标签纹理
  /// 1:1 合成进透镜
  DropletContentCapture? _cap;
  GlobalKey? _capKey;

  /// 液态顶层化门（全功能模式）：按压/拖拽期间水滴交顶层 overlay 渲染
  /// （按压放大鼓出 pill 缘），落定后交还树内静息水滴——两端静息几何
  /// 同配方无缝衔接。shader 不支持的环境恒 false（树内磨砂兜底）
  bool _liquidOn = false;
  bool _publishedLiquid = false;
  final GlobalKey _boxKey = GlobalKey();

  // standaloneOverlay 顶层水滴宿主状态：不再插进 root Navigator 的 Overlay
  //（root Overlay 位于 app.dart 的 FittedBox(uiScale) 内部，快照 s.rect 是
  // localToGlobal 视图全局坐标，放进去会被 FittedBox 二次缩放导致气泡中心
  // 偏上 0.1×y（uiScale=0.9 时偏 31~40px）且 shader screenRect 采样原点错位）。
  // 改为把通道登记进 topStandaloneDropletChannels，由应用根层 FittedBox 外
  // 的 Stack（与底栏水滴同层）统一渲染，坐标系严格 1:1。
  bool _standaloneRegistered = false;

  void _ensureStandaloneOverlay() {
    if (!widget.standaloneOverlay || _standaloneRegistered) return;
    final channel = widget.channel;
    if (channel == null || channel.disposed) return;
    _standaloneRegistered = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (channel.disposed) return;
      topStandaloneDropletChannels.register(channel);
    });
  }

  void _removeStandaloneOverlay() {
    final channel = widget.channel;
    _standaloneRegistered = false;
    if (channel != null) {
      // unregister 会 notifyListeners 触发应用根层 setState——dispose 可能处于
      // finalizeTree 锁树窗口，必须推迟到帧末执行。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        topStandaloneDropletChannels.unregister(channel);
      });
    }
  }

  @override
  void initState() {
    super.initState();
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
    _removeStandaloneOverlay();
    // 宿主若在树卸载前先 dispose 了 TabController，animation 已为空，需安全判空。
    widget.controller.animation?.removeListener(_onAnim);
    _tickerC?.dispose();
    _cap?.dispose();
    // dispose 可能处于锁树窗口：通道注销与 ValueNotifier 清空一律推迟到
    // 帧末，并由 clearSnapshotDeferred 内的 _disposed 守卫短路已释放通道。
    widget.channel?.clearSnapshotDeferred();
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
    _dragBase = widget.controller.index.toDouble();
    _dragPos = _dragBase;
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
    // 甩动换页:速度方向上取下一个整档(底栏同款语义)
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

    // 动画停帧后速度清零(controller 停止时不再回调,避免拉伸冻结)
    _framesSinceAnim++;
    if (_framesSinceAnim > 2) _animVel = 0;

    // 按压胀大:指数逼近目标(ease-out 手感,底栏 Curves.easeOut 等效;
    // 配方在库内 dropletApproachPress)
    _press = dropletApproachPress(_press, _pressTarget, dt);

    final vel = _dragActive ? _dragVel : _animVel;
    if (_dragActive) {
      // 拖拽中位置直跟手指,位置弹簧停用
      _pos = _dragPos;
      _posSpd = 0;
    } else {
      // 位置弹簧:追 controller 动画值(底栏 _move 同参)
      _posSpd += ((_animV - _pos) * 420 - _posSpd * 25.4) * dt;
      _pos += _posSpd * dt;
    }

    // 形变弹簧:速度归一(vn=|vel|/4)→ 横向拉伸 0.40、纵向压扁补偿 0.54,
    // 静止时弹簧回零(底栏拖拽同参,配方在库内 DropletDeformSpring)
    final vn = (vel.abs() / 4.0).clamp(0.0, 1.0);
    _defX.step(vn * kDropletDeformX, dt);
    _defY.step(-vn * kDropletDeformX * kDropletDeformCompY, dt);

    final settled = !_dragActive &&
        _animVel == 0 &&
        (_animV - _pos).abs() < 0.002 &&
        _posSpd.abs() < 0.001 &&
        _defX.settled &&
        _defY.settled &&
        (_pressTarget ? _press > 0.985 : _press < 0.015);
    // 液态顶层化门（全功能模式）：按压/拖拽即交顶层 overlay 渲染；
    // 落定且松手后交还树内静息水滴。持按住态 settled（胀满静止）不退出：
    // 松手后 ticker 重启继续衰减，顶层快照保持按住时被 pill 树盖不住的
    // 大尺寸观感
    if (_liquidOn) {
      if (settled && !_pressTarget && !_dragActive) _liquidOn = false;
    } else if (widget.channel != null &&
        ui.ImageFilter.isShaderFilterSupported &&
        (_pressTarget || _dragActive)) {
      _liquidOn = true;
    }
    if (settled) {
      _pos = _animV;
      _posSpd = 0;
      _defX.settle();
      _defY.settle();
      _press = _pressTarget ? 1.0 : 0.0;
      _ticker.stop();
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // translucent:水滴层在最上,命中同时放行底层 TabBar——点击归 TabBar,
    // 横向拖动归水滴(底栏同款拖动换页手势)。Listener 抓按压胀大。
    // Listener 必须显式 translucent：默认 deferToChild 只在子级被命中时
    // 才进命中路径，而本层子树只有 IgnorePointer 包住的水滴透镜（TabBar
    // 是兄弟节点）——静息态按压永远收不到 pointerDown（顶栏按压放大
    // 失效的根因；底栏 tabRow 是子级所以无此问题）
    return Listener(
      behavior: HitTestBehavior.translucent,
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
          final sx = 1 + _defX.x;
          final sy = 1 + _defY.x;
          // 树内按压胀大（底栏 k 公式同构 2026-11-26 用户定稿，增益在库内
          // kDropletPressGain/kDropletBulge）：横向 ×(1+0.39p)、纵向鼓出
          // 补偿 ×1.35——胶囊嵌在 pill 内，纵向钳到 pill 高防硬裁边
          final k = 1 + _press * kDropletPressGain;
          final hFactor = math.min(
            1 + _press * kDropletPressGain * kDropletBulge,
            widget.barHeight / dropH,
          );
          final w = (tabW - 8) * k;
          final h = dropH * hFactor;
          // 液态顶层几何（全功能模式，底栏按压放大同款、不钳 pill 高）：
          // 增益恢复底栏同款（kDropletPressGain/kDropletBulge）：横向胀
          // 大、纵向鼓出全量，叠加拖拽形变 sx/sy（拉伸/压扁烘进 rect，
          // 顶层只做剪切 Transform）——渲染交应用顶层 DropletOverlayHost，
          // 树内透镜停绘防双影
          final liquid = _liquidOn;
          // 液态胀大恢复底栏同款增益（kDropletPressGain 0.39/纵向补偿
          // ×kDropletBulge 1.35）：顶栏加强档（0.5/1.7）用户实测胀大
          // 过大，要求恢复原大小
          final wL = (tabW - 8) * (1 + _press * kDropletPressGain) * sx;
          final hL =
              dropH * (1 + _press * kDropletPressGain * kDropletBulge) * sy;
          final leftL = _pos * tabW + 4 + (tabW - 8) / 2 - wL / 2;
          final topL = constraints.maxHeight / 2 - hL / 2;
          final liquidRect = Rect.fromLTWH(leftL, topL, wL, hL);
          final isDark = Theme.of(context).brightness == Brightness.dark;
          // 液态透镜参数（底栏 _SlidingNavBottom 同配方）：depth=按压+速度
          // 分量（mf），band 10→30dp 随按压、refract 14/56×1.25 恒定全强度

          // 内容捕获（公共类）：按压/拖拽变形中跳过（歪纹理防烘焙）
          final capKey = widget.contentCaptureKey;
          if (capKey != null) {
            if (!identical(_capKey, capKey)) {
              _capKey = capKey;
              _cap?.dispose();
              _cap = DropletContentCapture(
                captureKey: capKey,
                // 纹理到货即重建：指示器静止后不再 tick，不重建则树内
                // 静息透镜永远读不到捕获纹理（灰玻璃泡盖住标签）
                onChanged: () {
                  if (mounted) setState(() {});
                },
              );
            }
            // 落定门可配（captureSettleGate，默认零门即刻落捕）：底栏
            // 2.5s 首捕门防的是栏内容 stagger/pop 内容级动画烘焙放大帧；
            // 顶栏 pill 无此类内容动画用零门——冷进页面后百 ms 内纹理
            // 就绪（配合孔/透镜门控，窗口期真实标签完整显示，
            // 「初始化不可见」消除）
            _cap!.schedule(
              context: context,
              busy: _pressTarget || _dragActive,
              settleGate: widget.captureSettleGate,
            );
          }
          // 悬浮底栏 1:1 同源配方：静息/液态同一连续 stadium 胶囊几何，不跳变
          final double effPress = math.max(
            _press,
            flightBloomFor(_pos, _animV, _animVel),
          );
          final double velPxD =
              (_dragActive ? _dragVel : _animVel).abs() * tabW;
          final double dragMfLocal = dropletVelocityMf(velPxD);
          final double mfVal = math.max(effPress, dragMfLocal);
          final bool dropletOn = _dragActive ||
              _press > 0.005 ||
              dragMfLocal > 0.005 ||
              flightBloomFor(_pos, _animV, _animVel) > 0.005;
          double kOverlay = 1.0 +
              dragMfLocal * kDropletVelocityGain +
              effPress * kDropletPressGain;
          kOverlay = math.min(kOverlay, kDropletPressCap);
          final double stretchX = _dragActive ? _defX.x : 0.0;
          final double stretchY = _dragActive ? _defY.x : 0.0;
          final double sxB = kOverlay * (1.0 + stretchX);
          final double syB = kOverlay * (1.0 + stretchY);
          final double wOverlay = (tabW - 8) * sxB;
          final double hOverlay = dropH * (1.0 + (syB - 1.0) * kDropletBulge);
          double cxOverlay = _pos * tabW + tabW / 2;
          final double wallLo = wOverlay / 2;
          final double wallHi = tabCount * tabW - wOverlay / 2;
          if (wallHi >= wallLo) cxOverlay = cxOverlay.clamp(wallLo, wallHi);

          if (widget.standaloneOverlay) {
            _ensureStandaloneOverlay();
            final activeVisible = TickerMode.valuesOf(context).enabled &&
                (ModalRoute.of(context)?.isCurrent ?? true);
            // 纹理捕获：静息与松手后持续保持新鲜（标签 alpha 供 compositeIcon 重着色）
            _cap!.schedule(
              context: context,
              busy: _pressTarget || _dragActive,
              settleGate: widget.captureSettleGate,
            );
            final ch = widget.channel!;
            final out = widget.dropletRectOut;
            if (out != null && out.value != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && out.value != null) out.value = null;
              });
            }
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || ch.disposed) return;
              if (!activeVisible && !ch.hidden.value) {
                ch.hidden.value = true;
              } else if (activeVisible && ch.hidden.value) {
                ch.hidden.value = false;
              }
              final b =
                  _boxKey.currentContext?.findRenderObject() as RenderBox?;
              if (b == null || !b.attached || !b.hasSize) return;
              final leftX =
                  b.localToGlobal(Offset(cxOverlay - wOverlay / 2, 0)).dx;
              final rightX =
                  b.localToGlobal(Offset(cxOverlay + wOverlay / 2, 0)).dx;
              final boxZeroY = b.localToGlobal(Offset.zero).dy;
              final hGlobal =
                  (b.localToGlobal(Offset(0, hOverlay)).dy - boxZeroY).abs();
              // 悬浮底栏 anchorGroupCyLocal 同源：水滴纵向中心锚定真实 TabBar
              // 内容边界的屏幕视觉中心，避免内层 Stack 高度/padding 差异让水滴
              // 偏上偏离标签文字中心。
              final contentRo =
                  widget.contentCaptureKey?.currentContext?.findRenderObject();
              final double contentTop;
              final double contentH;
              final double contentLeft;
              if (contentRo is RenderBox &&
                  contentRo.attached &&
                  contentRo.hasSize) {
                final cZero = contentRo.localToGlobal(Offset.zero);
                contentLeft = cZero.dx;
                contentTop = cZero.dy;
                contentH = (contentRo
                            .localToGlobal(Offset(0, contentRo.size.height))
                            .dy -
                        contentTop)
                    .abs();
              } else {
                contentLeft = b.localToGlobal(Offset.zero).dx;
                contentTop = boxZeroY;
                contentH =
                    (b.localToGlobal(Offset(0, b.size.height)).dy - boxZeroY)
                        .abs();
              }
              final iconOriginNow = Offset(contentLeft, contentTop);
              final cyGlobal = contentTop + contentH / 2;
              final rect = Rect.fromCenter(
                center: Offset((leftX + rightX) / 2, cyGlobal),
                width: (rightX - leftX).abs(),
                height: hGlobal,
              );
              final barTop = boxZeroY;
              final barHeight = contentH;
              final visualScale =
                  hOverlay > 0.5 ? (rect.height / hOverlay).abs() : 1.0;
              final refractVal = dropletRefractBase(dropH) *
                  kDropletRefractBoost *
                  visualScale;
              final bandVal = dropletBand(dropH, mfVal) * visualScale;
              ch.barTexture.value = _cap?.texture;
              final prev = ch.snapshot.value;
              final changed = prev == null ||
                  prev.rect != rect ||
                  prev.liquid != dropletOn ||
                  prev.press != _press ||
                  prev.radius != rect.shortestSide / 2 ||
                  prev.refract != refractVal ||
                  prev.band != bandVal ||
                  prev.depth != mfVal ||
                  prev.shear !=
                      (_dragActive ? _dragVel : _animVel).sign *
                          _defX.x *
                          0.12 ||
                  prev.barTop != barTop ||
                  prev.barHeight != barHeight ||
                  prev.iconOrigin != iconOriginNow;
              if (changed) {
                ch.snapshot.value = DropletOverlaySnapshot(
                  rect: rect,
                  iconOrigin: iconOriginNow,
                  shear:
                      (_dragActive ? _dragVel : _animVel).sign * _defX.x * 0.12,
                  liquid: dropletOn,
                  radius: rect.shortestSide / 2,
                  refract: refractVal,
                  band: bandVal,
                  chroma: 0.5,
                  depth: mfVal,
                  press: _press.clamp(0.0, 1.0),
                  isDark: isDark,
                  barTop: barTop,
                  barHeight: barHeight,
                );
              }
            });
            // standalone 顶层水滴宿主渲染：树内不再叠任何透镜/灰层，真实点击命中归 TabBar
            return Stack(
              key: _boxKey,
              clipBehavior: Clip.none,
              children: const [SizedBox.expand()],
            );
          }

          // 兼容旧的外部 channel 模式（保留原行为）
          final mfLegacy = math.max(
              _press,
              dropletVelocityMf(
                  (_dragActive ? _dragVel : _animVel).abs() * tabW));
          final out = widget.dropletRectOut;
          if (out != null) {
            final holeOn = liquid;
            final left = _pos * tabW + 4 - (w - (tabW - 8)) / 2;
            final top = (constraints.maxHeight - h) / 2;
            if (holeOn || out.value != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                final r = holeOn
                    ? (liquid ? liquidRect : Rect.fromLTWH(left, top, w, h))
                    : null;
                if (out.value != r) out.value = r;
              });
            }
          }
          final channel = widget.channel;
          if (channel != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              if (liquid) {
                final ro = _boxKey.currentContext?.findRenderObject();
                if (ro is! RenderBox || !ro.attached || !ro.hasSize) return;
                final rect = Rect.fromPoints(
                  ro.localToGlobal(liquidRect.topLeft),
                  ro.localToGlobal(liquidRect.bottomRight),
                );
                _publishedLiquid = true;
                channel.barTexture.value = _cap?.texture;
                channel.snapshot.value = DropletOverlaySnapshot(
                  rect: rect,
                  radius: rect.shortestSide / 2,
                  refract: dropletRefractBase(dropH) *
                      kDropletRefractBoost *
                      kTopDropletRefractBoost,
                  band: dropletBand(dropH, mfLegacy),
                  chroma: 0.5,
                  depth: mfLegacy.clamp(0.0, 1.0),
                  press: _press.clamp(0.0, 1.0),
                  shear:
                      (_dragActive ? _dragVel : _animVel).sign * _defX.x * 0.15,
                  liquid: true,
                  barTop: _cap?.texture?.rect.top ?? 0,
                  barHeight: _cap?.texture?.rect.height ?? widget.barHeight,
                  isDark: isDark,
                );
              } else if (_publishedLiquid) {
                _publishedLiquid = false;
                channel.snapshot.value = null;
              }
            });
          }
          return Stack(
            key: _boxKey,
            clipBehavior: Clip.none,
            children: [
              if (!liquid)
                Positioned(
                  left: _pos * tabW + 4 - (w - (tabW - 8)) / 2,
                  top: (constraints.maxHeight - h) / 2,
                  width: w,
                  height: h,
                  child: IgnorePointer(
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.diagonal3Values(sx, sy, 1),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.07)
                              : Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(h / 2),
                        ),
                        child: CustomPaint(
                          painter: DropletEdgePainter(
                            _press.clamp(0.0, 0.35),
                            isDark,
                            thicknessShadow: false,
                          ),
                        ),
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
///
/// 按压放大鼓出 pill 缘：传 [channel]（应用顶层挂 DropletOverlayHost
/// 消费同通道）即启用全功能液态顶层化，不传则树内钳高渲染。
class DropletTabBarPill extends StatefulWidget {
  const DropletTabBarPill({
    super.key,
    required this.controller,
    required this.tabs,
    this.height = 48,
    this.channel,
    this.accentColor,
    this.blurSigma = 10,
    this.fill,
  });

  final TabController controller;
  final List<Widget> tabs;
  final double height;

  /// 顶层水滴通道：透传给 [LiquidDropletTabIndicator]（null=纯树内）
  final DropletOverlayChannel? channel;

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
                        labelPadding: const EdgeInsets.symmetric(horizontal: 8),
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
                  channel: widget.channel,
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
