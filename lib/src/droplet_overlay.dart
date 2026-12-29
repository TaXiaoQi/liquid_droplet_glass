import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'droplet_lens.dart';
import 'droplet_texture.dart';

/// 透镜内栏带判定缘内缩（逻辑像素）：传给 LiquidDropletLens.barTop/
/// barBottom 时上下缘各收 4px，透镜内白带从整条栏高收窄成中央细带、
/// 缘区改读页面原始内容（宿主统一施加，写入方无需关心）
const double kLensBarBandInset = 4.0;

/// 顶层水滴快照：一个液态水滴源（底栏指示水滴/顶栏 tab 水滴）每帧把
/// 几何与透镜参数写进通道快照，[DropletOverlayHost] 在应用最顶层独立
/// 渲染——水滴不再被源所在子树裁剪，长按按压放大可鼓出栏缘/pill 缘、
/// 覆盖并折射上方内容（对齐 B 站参考效果）。
///
/// 几何口径：rect 为屏幕逻辑坐标（写入方帧末 localToGlobal 实测，含
/// 祖先 paint 变换），与捕获纹理 rect 同一坐标系。
class DropletOverlaySnapshot {
  const DropletOverlaySnapshot({
    required this.rect,
    required this.shear,
    required this.liquid,
    required this.radius,
    required this.refract,
    required this.band,
    required this.chroma,
    required this.depth,
    required this.press,
    required this.isDark,
    required this.barTop,
    required this.barHeight,
    this.iconOrigin,
  });

  /// 水滴屏幕坐标矩形（帧末实测，含显隐动画等 paint 变换）
  final Rect rect;

  /// 拖拽水平剪切（果冻拉伸的斜切分量）
  final double shear;

  /// true=液态水滴（按住/滑动中），false=静息浅色胶囊
  final bool liquid;
  final double radius;
  final double refract;
  final double band;
  final double chroma;

  /// 凸透镜深度（按压渐强；驱动 shader 全表面放大+边带径向）
  final double depth;
  final double press;
  final bool isDark;

  /// 栏/ pill 玻璃面顶缘的全局逻辑 Y（帧末实测）：透镜「栏带判据」
  /// 与反圆孔裁剪的几何依据
  final double barTop;

  /// 栏/ pill 玻璃面的视觉高度（逻辑口径）：色散外溢带 = 水滴半径 −
  /// 栏轨半高（彩虹只画水滴超出栏缘的月牙带）
  final double barHeight;

  /// 捕获纹理在当前帧的全局原点（与 [rect] 同一 postFrame 实测）。
  /// 纹理像素在纹理内部坐标固定；路由平移/推入覆盖时 barTexture.rect.topLeft
  /// 只是上次落捕时刻的旧全局原点（抓帧有双帧稳定门+120ms 节流，且静止不
  /// rebuild 时不再重捕），拿它当 uIconOrigin 会让水滴内的标签采样整体偏移
  /// 而孔裁在新位置——表现为胶囊内文字错位重影、某标签被孔裁没消失。
  /// null 时回退 barTexture.rect.topLeft（兼容旧写入方）。
  final Offset? iconOrigin;
}

/// 孔裁剪门控（底栏/顶栏同语义，抽自底栏 _DropletHoleClipper.active）：
/// 液态恒开孔——水滴正在顶层 overlay/透镜渲染，真实标签必须让位合成
/// 纹理（不裁成双影）；静息仅在栏内容纹理就绪后开孔——纹理未到货时
/// 静息水滴无图标/标签可合成（overlay 静息门控不渲染/树内透镜空玻璃），
/// 孔开着会把真实标签裁没 = 灰色空胶囊盖住页签（冷启动「初始化不可见」
/// 的根因）。两种源写孔矩形/裁孔时统一用本谓词判定。
bool dropletHoleActive({required bool liquid, required bool textureReady}) =>
    liquid || textureReady;

/// 顶层水滴通道：一个液态水滴源一条（快照 + 栏内容纹理 + 页面纹理）。
/// 写入方（指示器/底栏）逐帧更新，[DropletOverlayHost] 监听渲染。
///
/// 纹理所有权归写入方：旧图在替换帧末释放，写入方负责保证通道不引用
/// 已释放的 image（替换帧末同步写入新纹理）。纹理不清不释放以便源
/// 卸载重挂时继承（跳过入场动画首捕门，静息图标即刻恢复）。
class DropletOverlayChannel {
  /// 水滴快照（帧末写入，null=无水滴/退场）
  final ValueNotifier<DropletOverlaySnapshot?> snapshot = ValueNotifier(null);

  /// 栏内容捕获纹理（透镜采样器 1）：图标行 1:1 合成进透镜
  final ValueNotifier<DropletTexture?> barTexture = ValueNotifier(null);

  /// 页面原始内容捕获纹理（透镜采样器 2）：液态透镜直接折射原始页面
  /// 内容（null=未捕获，shader 退回玻璃面分支）
  final ValueNotifier<DropletTexture?> pageTexture = ValueNotifier(null);

  /// 通道级显隐（standaloneOverlay 页面被覆盖/TickerMode 关闭时置 true）。
  /// 由写入方在 postFrame 回调里修改（避开锁树/构建期通知），
  /// DropletOverlayHost 监听并在 hidden=true 时直接跳过透镜子树构建。
  final ValueNotifier<bool> hidden = ValueNotifier(false);

  /// 帧末清空快照（源卸载/降级路径用）：dispose 可能发生在 finalizeTree
  /// 的锁定树窗口，同步写 [snapshot] 会通知宿主在锁定树中 setState 抛
  /// 「widget tree was locked」异常——统一推迟到帧末写入，写入方不再
  /// 各自维护同款 postFrame 样板
  void clearSnapshotDeferred() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 只清快照，绝不清 barTexture：navDropletTabTexture 就是
      // bottomBarDropletChannel.barTexture，底栏 push 卸载重挂依赖它
      // 继承上一次捕获纹理以恢复静息水滴（清空会导致 requireBarTextureAtRest
      // 门在返回后持续关闭、底栏水滴不回来）。
      if (!_disposed) snapshot.value = null;
    });
  }

  bool _disposed = false;

  /// 通道是否已释放（外部写入方异步帧末回调写入前据此短路）
  bool get disposed => _disposed;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    // 直接 dispose ChangeNotifier（内部摘除全部监听器且不 notify），
    // 绝不在 dispose/锁树窗口赋 value（赋值会同步 setState 抛 widget tree was locked）。
    snapshot.dispose();
    barTexture.dispose();
    pageTexture.dispose();
    hidden.dispose();
  }
}

/// 顶层水滴通道注册表：供多个需要并发显示的独立水滴（如曲库上下两行
/// 分段胶囊各自的 standaloneOverlay 水滴）把通道登记进来，由应用根层
/// （uiScale FittedBox 之外的顶层 Stack）统一为每个通道渲染一个
/// DropletOverlayHost——保证宿主 Stack 局部坐标与快照 rect 的
/// localToGlobal 视图全局坐标严格同系，消除 FittedBox 二次缩放偏位。
class DropletOverlayChannelRegistry extends ChangeNotifier {
  final List<DropletOverlayChannel> _channels = [];

  List<DropletOverlayChannel> get channels =>
      List<DropletOverlayChannel>.unmodifiable(_channels);

  void register(DropletOverlayChannel channel) {
    if (_channels.contains(channel)) return;
    _channels.add(channel);
    notifyListeners();
  }

  void unregister(DropletOverlayChannel channel) {
    if (_channels.remove(channel)) {
      notifyListeners();
    }
  }
}

/// 顶栏 standaloneOverlay 独立水滴的全局通道注册表（应用根层监听渲染）
final topStandaloneDropletChannels = DropletOverlayChannelRegistry();

/// 底栏指示水滴通道（shell 底栏写，应用顶层宿主渲染）
final bottomBarDropletChannel = DropletOverlayChannel();

/// 顶栏 tab 水滴通道（LiquidGlassTabIndicator 写，应用顶层宿主渲染）
final topTabDropletChannel = DropletOverlayChannel();

/// 顶层水滴宿主：挂在应用 builder Stack 中 mini 播放条之上（Positioned
/// .fill 自带），位于一切页面 chrome 之上。水滴独立于源子树渲染——
/// 按压放大鼓出栏缘、覆盖并折射上方内容。
///
/// 底栏用法（chrome 显隐门控）：`hidden` 传 chrome 显隐结果、
/// `hiddenOpacity` 传毛玻璃保温地板（shader 0.01 保温防重显黑闪）、
/// `requireBarTextureAtRest` 传 true——静息水滴等栏内容纹理到货才渲染
/// （冷启动首捕有入场动画门，窗口期内透镜无图标可合成，只剩灰玻璃泡
/// 盖在孔洞上；液态不等，折射内容本身是主角）。
///
/// 顶栏 pill 用法：全部默认参数——快照存在即渲染、清除即退场（快照由
/// 指示器生命周期兜底回收，无 chrome 显隐错位问题），无淡入淡出
/// （hidden 恒 false 时 AnimatedOpacity 恒 1.0 不产生动画，落定交还
/// 树内静息水滴不会出现双影过渡）。
class DropletOverlayHost extends StatefulWidget {
  const DropletOverlayHost({
    super.key,
    required this.channel,
    this.hidden = false,
    this.hiddenOpacity = 0.0,
    this.requireBarTextureAtRest = false,
    this.snapshotImage,
    this.snapshotOriginPx = Offset.zero,
    this.snapshotExtentPx = Size.zero,
  });

  final DropletOverlayChannel channel;

  /// chrome（栏/ pill 所在的壳层）整体隐藏：不渲染快照且透明度落到
  /// [hiddenOpacity]。快照是逐帧写入的「活性数据」，chrome 隐藏后不再
  /// 更新，残留旧几何会被全亮画成灰圆残影（Impeller 下 0.01 兜底绘制
  /// 也会以异常 alpha 泄漏）
  final bool hidden;

  /// hidden 时的透明度地板（AnimatedOpacity，240ms easeOutCubic）
  final double hiddenOpacity;

  /// 静息（liquid=false）是否等待栏内容纹理到货才渲染（底栏 true，见
  /// 类注释；顶栏 pill 静息交还树内渲染，false）

  /// Chrome 缓存帧快照（宿主传入，透镜采样器 3）：顶层透镜栏带折射源。
  /// 顶层 overlay 实时 backdrop 采样在部分 Impeller 设备上读黑（真机
  /// 实测静息水滴栏带黑块）——帧里烘的正是无图标栏面（真实图标已孔裁
  /// 剪让位）。调用方随 chromeGlassFrame 更新重建本宿主即可换帧。
  /// null = 实时 backdrop 路径（既有行为）
  final ui.Image? snapshotImage;

  /// 快照源左上角（屏幕物理 px）：帧图锚定 chrome 面并集左上角
  final Offset snapshotOriginPx;

  /// 快照源宽高（屏幕物理 px）＝并集×dpr
  final Size snapshotExtentPx;
  final bool requireBarTextureAtRest;

  @override
  State<DropletOverlayHost> createState() => _DropletOverlayHostState();
}

class _DropletOverlayHostState extends State<DropletOverlayHost> {
  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(covariant DropletOverlayHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.channel, widget.channel)) _listen();
  }

  Listenable? _merged;

  void _listen() {
    _merged?.removeListener(_onChanged);
    _merged = Listenable.merge([
      widget.channel.snapshot,
      widget.channel.barTexture,
      widget.channel.pageTexture,
      widget.channel.hidden,
    ]);
    _merged!.addListener(_onChanged);
  }

  @override
  void dispose() {
    _merged?.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.channel.snapshot.value;
    final barTex = widget.channel.barTexture.value;
    final pageTex = widget.channel.pageTexture.value;
    final hiddenNow = widget.hidden || widget.channel.hidden.value;
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          // hidden 恒 false 的宿主（顶栏 pill）恒 1.0，不产生过渡动画
          opacity: hiddenNow ? widget.hiddenOpacity : 1.0,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (!hiddenNow &&
                  s != null &&
                  (s.liquid ||
                      !widget.requireBarTextureAtRest ||
                      barTex != null))
                Positioned.fromRect(
                  rect: s.rect,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(0, 1, s.shear),
                        child: ClipRRect(
                          // 胶囊水滴：圆角 = rect 高/2 成 stadium，与
                          // 写入方裁剪路径严格同源
                          borderRadius: BorderRadius.circular(
                            s.rect.height / 2,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: LiquidDropletLens(
                            radius: s.radius,
                            // 玻璃几何直传（与 Positioned.fromRect 同一
                            // rect）：透镜 SDF 与裁剪 stadium 逐帧严格
                            // 同源，防快帧月牙残影
                            screenRect: s.rect,
                            press: s.press,
                            depth: s.liquid
                                ? s.depth.clamp(0.0, 1.0)
                                : 0.0,
                            refract: s.refract,
                            band: s.band,
                            chroma: s.chroma,
                            isDark: s.isDark,
                            // 透镜内图标 accent 重着色：基础行全灰，
                            // 高亮由透镜承担
                            iconAccent:
                                Theme.of(context).colorScheme.primary,
                            // 栏顶/栏底 y：透镜「完整区域画面」归属判据，
                            // 上下缘各内缩 kLensBarBandInset
                            barTop: s.barTop + kLensBarBandInset,
                            barBottom:
                                s.barTop + s.barHeight - kLensBarBandInset,
                            // 色散外溢带：水滴超出栏缘的溢出量，彩虹只
                            // 画上下缘外溢月牙带
                            gapBand: math.max(
                              0.0,
                              s.radius - s.barHeight / 2,
                            ),
                            iconImage: barTex?.image,
                            iconOrigin: s.iconOrigin ??
                                barTex?.rect.topLeft ??
                                Offset.zero,
                            iconSize: barTex?.rect.size ?? Size.zero,
                            pageImage: pageTex?.image,
                            pageOrigin:
                                pageTex?.rect.topLeft ?? Offset.zero,
                            pageSize: pageTex?.rect.size ?? Size.zero,
                            snapshotImage: widget.snapshotImage,
                            snapshotOriginPx: widget.snapshotOriginPx,
                            snapshotExtentPx: widget.snapshotExtentPx,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
