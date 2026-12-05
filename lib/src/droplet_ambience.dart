import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// 水滴透镜的环境信号（app 全局滚动/拖拽/转场的注入点）。
///
/// 包内不监听具体业务滚动：宿主 app 把自己的全局滚动偏移、拖拽态、
/// 换页转场态喂进来，LiveLiquidSurface 用它们做「空闲冻结 + 滚动唤醒」
/// 的渲染节流。默认全是静默值——不接也能跑，只是波动相位永不刷新
/// （几何/折射仍随宿主 rebuild 刷新）。
abstract final class DropletAmbience {
  /// 全局滚动偏移（逻辑 px）。shader 槽 2 消费。
  static final ValueNotifier<double> scrollOffset = ValueNotifier(0);

  /// 滚动 tick：宿主每次滚动事件 +1，唤醒液态波动渲染。
  static final ValueNotifier<int> scrollTick = ValueNotifier(0);

  /// 拖拽中（列表/横滑按住未松）：唤醒液态渲染。
  static final ValueNotifier<bool> isDragging = ValueNotifier(false);

  /// 页面换页转场中：true 时液态波动静默（retained 合成器继续采样
  /// backdrop，仅相位冻结），防转场逐帧重建掉帧。
  static final ValueNotifier<bool> isTransitioning = ValueNotifier(false);
}
