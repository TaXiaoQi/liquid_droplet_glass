import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'dart:ui' as ui;

import 'droplet_content_capture.dart';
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
  });

  final TabController controller;

  final double barHeight;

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
    widget.controller.animation!.removeListener(_onAnim);
    _tickerC?.dispose();
    _cap?.dispose();
    // 液态中卸载（页面 pop）：帧末清顶层快照，防顶层残影（库内通道
    // 统一生命周期口——dispose 可能发生在锁定树窗口，帧末写入同底栏）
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
          final velPx = (_dragActive ? _dragVel : _animVel).abs() * tabW;
          final dragMf = dropletVelocityMf(velPx);
          final mf = math.max(_press, dragMf);
          final tex = _cap?.texture;
          final barRect = tex?.rect;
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
          // 水滴胶囊矩形逐帧输出（孔裁剪消费）：本地坐标与 Positioned 同源；
          // 液态期间孔跟顶层放大 rect（真实标签在放大水滴内让位捕获纹理）。
          // 开孔门控=库内 dropletHoleActive（底栏同语义）：液态恒开、静息
          // 等纹理就绪——纹理未到货时静息透镜无标签可合成，孔开着会把
          // 真实标签裁没成灰空胶囊；门关时清矩形收回孔，让真实标签回归
          final out = widget.dropletRectOut;
          if (out != null) {
            final holeOn = dropletHoleActive(
              liquid: liquid,
              textureReady: capKey == null || tex != null,
            );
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
          // 顶层快照发布/回收（全功能模式，帧末实测，底栏 _syncSnapshot
          // 同构）：rect 两角同过祖先 paint 变换（FittedBox 样式缩放等），
          // 与 shader 屏幕物理像素采样坐标系一致。渲染交应用顶层
          // DropletOverlayHost（库内通用机制），树内透镜停绘防双影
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
                // 栏内容纹理进通道（宿主消费）：帧末执行时读取最新捕获，
                // 旧图替换与释放的时序由写入方保证通道不引用已释放 image
                //（见 DropletOverlayChannel 所有权注释）
                channel.barTexture.value = _cap?.texture;
                channel.snapshot.value = DropletOverlaySnapshot(
                  rect: rect,
                  radius: rect.shortestSide / 2,
                  // 折射深度：底栏配方 ×kTopDropletRefractBoost（顶栏胶囊
                  // 四周白边距、原尺寸水滴够不到页面内容，弯折深度须对齐
                  // 底栏绝对量，pill 边缘线才能在镜缘环带里明显绕行）
                  refract: dropletRefractBase(dropH) *
                      kDropletRefractBoost *
                      kTopDropletRefractBoost,
                  band: dropletBand(dropH, mf),
                  chroma: 0.5,
                  depth: mf.clamp(0.0, 1.0),
                  press: _press.clamp(0.0, 1.0),
                  shear:
                      (_dragActive ? _dragVel : _animVel).sign * _defX.x * 0.15,
                  liquid: true,
                  // pill 内容区（TabBar 捕获 rect）顶缘全局 Y 与高度：透镜
                  // 「栏带判据」与色散外溢带（gapBand = radius − barHeight/2）
                  barTop: tex?.rect.top ?? 0,
                  barHeight: tex?.rect.height ?? widget.barHeight,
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
            // 按压胀大允许越出槽位（Stack 默认 hardEdge 会裁掉 Bloom）
            clipBehavior: Clip.none,
            children: [
              // 全功能模式液态期间树内透镜停绘（渲染已交顶层 overlay，
              // 防双影）；简单模式无顶层化，树内透镜全程渲染（按压胀大
              // 走钳 pill 高的树内档）。Listener/GestureDetector 外层保留，
              // 命中测试不变。
              // 静息透镜等纹理就绪才渲染（库内宿主 requireBarTextureAtRest
              // 同语义、dropletHoleActive 同门）：无纹理的透镜是空玻璃泡，
              // 画出来就是盖住页签的灰胶囊（初始化不可见）；窗口期孔同关，
              // 真实标签完整显示，纹理到货帧透镜+孔同帧出现无缝接管
              if (!liquid && (capKey == null || tex != null))
                Positioned(
                  left: _pos * tabW + 4 - (w - (tabW - 8)) / 2,
                  top: (constraints.maxHeight - h) / 2,
                  width: w,
                  height: h,
                  child: IgnorePointer(
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.diagonal3Values(sx, sy, 1)
                        ..setEntry(0, 1,
                            (_dragActive ? _dragVel : _animVel).sign *
                                _defX.x *
                                0.15),
                      // 液态水滴透镜（公共类 LiquidDropletLens，底栏静息/
                      // 按压水滴同一管线）：droplet 分支全表面放大+边带折射
                      //+色散+捕获标签纹理 1:1 合成+tint 动态反色+rim 高光
                      child: LiquidDropletLens(
                        radius: h / 2,
                        press: _press.clamp(0.0, 1.0),
                        depth: mf,
                        band: dropletBand(dropH, mf),
                        refract:
                            dropletRefractBase(dropH) * kDropletRefractBoost,
                        chroma: 0.5,
                        isDark: isDark,
                        iconImage: tex?.image,
                        iconOrigin: tex?.rect.topLeft ?? Offset.zero,
                        iconSize: tex?.rect.size ?? Size.zero,
                        iconAccent:
                            widget.accentColor ?? Theme.of(context).colorScheme.primary,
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
