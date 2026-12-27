import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'droplet_texture.dart';

/// 栏内容纹理捕获器：帧末对 RepaintBoundary 做几何稳定门（连续两帧
/// rect 一致才落捕）+ 120ms 节流 toImage。变形/按压/拖拽中跳过（歪
/// 纹理防烘焙）。旧图替换帧末释放。宿主持有一例，每帧调 [schedule]。
class DropletContentCapture {
  DropletContentCapture({
    required this.captureKey,
    this.onChanged,
    DateTime? now,
  }) : bornAt = now ?? DateTime.now();

  /// 包住待捕获内容的 RepaintBoundary 键
  final GlobalKey captureKey;

  /// 纹理到货/替换回调：捕获器不持有 Element，宿主（指示器）在回调里
  /// 自行 setState——否则静止后不再 rebuild 的宿主永远读不到 texture
  ///（树内透镜无纹理 = 灰玻璃泡盖住真实标签）
  final VoidCallback? onChanged;

  /// 装载时刻：入场动画窗口（默认 2.5s）内的首捕会把放大帧烘焙进纹理，
  /// 推迟到窗口后（settleGate 传 Duration.zero 关闭该门）
  final DateTime bornAt;

  DropletTexture? texture;
  DateTime _texAt = DateTime.fromMillisecondsSinceEpoch(0);
  Rect? _lastRect;
  int _retries = 0;
  bool _scheduled = false;

  void schedule({
    required BuildContext context,
    required bool busy,
    Duration settleGate = const Duration(milliseconds: 2500),
  }) {
    if (busy || _scheduled) return;
    if (texture != null &&
        DateTime.now().difference(_texAt).inMilliseconds < 120) {
      return;
    }
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      _captureWhenStable(context, settleGate);
    });
  }

  void _captureWhenStable(
    BuildContext context,
    Duration settleGate,
  ) async {
    final ro = captureKey.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary ||
        !ro.attached ||
        !ro.hasSize ||
        ro.size.isEmpty) {
      return;
    }
    if (kDebugMode && ro.debugNeedsPaint) {
      // debug 下边界尚待绘制：静默放弃会让顶栏指示器这类「静止后不再
      // rebuild」的宿主永远捕不到纹理（孔已裁、图标缺失 = 空胶囊），
      // 必须自续重探直至落捕
      if (_retries < 40) {
        _retries++;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _captureWhenStable(context, settleGate);
        });
      }
      return;
    }
    final topLeft = ro.localToGlobal(Offset.zero);
    final bottomRight =
        ro.localToGlobal(Offset(ro.size.width, ro.size.height));
    final rect = Rect.fromPoints(topLeft, bottomRight);
    if (_lastRect != rect) {
      _lastRect = rect;
      if (_retries < 40) {
        _retries++;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _captureWhenStable(context, settleGate);
        });
      }
      return;
    }
    _retries = 0;
    if (settleGate > Duration.zero &&
        texture == null &&
        DateTime.now().difference(bornAt) < settleGate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _captureWhenStable(context, settleGate);
      });
      return;
    }
    try {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      // 同步抓帧（Scene.toImageSync）：toImage 读回型在部分 Impeller
      // 设备上静默失败（宿主真机实证，底栏同源病），失败被吞后 texture
      // 恒 null，静息透镜/孔裁剪永远等不到纹理
      final img = captureBoundarySync(ro, dpr);
      if (img == null) return;
      final old = texture;
      texture = DropletTexture(image: img, rect: rect);
      _texAt = DateTime.now();
      onChanged?.call();
      if (old != null) {
        // 延迟两帧释放（不能一帧）：消费方（透镜/宿主）在替换次帧的
        // build 才换新纹理，而其 LiveLiquidSurface 的 tick 在次帧
        // beginFrame 更早执行——一帧释放会让 tick 仍持旧图触发
        // setImageSampler(disposed) 崩溃（真机「Image has been disposed」
        // 中断 beginFrame，当帧孔裁剪/快照/透镜更新全部丢帧 = 残影）。
        // 两帧后消费方必已换新（onChanged→setState 次帧重建），旧图
        // 自此再无人采样
        WidgetsBinding.instance.addPostFrameCallback((_) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => old.image.dispose(),
          );
        });
      }
    } catch (_) {
      // 捕获失败保持上次纹理（透镜退化为纯玻璃面折射，不闪黑）
    }
  }

  /// 卸载时旧图延迟释放（shader/raster 可能仍在采样上一帧的层）。
  /// 两帧口径（与替换路径一致）：透镜 tick 在次帧 beginFrame 早于
  /// build，单帧释放会让 tick 仍持旧图触发 setImageSampler 断言
  /// （真机点击换页 toast：painting.dart 6490）
  void dispose() {
    final tex = texture;
    texture = null;
    if (tex != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => tex.image.dispose(),
        );
      });
    }
  }
}

/// 顶栏水滴胶囊孔裁剪：水滴透镜内真实内容让位 shader 重画的 1:1 捕获
/// 纹理（按压放大时 backdrop 内容被放大、与 1:1 合成纹理成双影，孔裁
/// 剪消除）。胶囊矩形由指示器逐帧写入 [rect]；null = 无水滴（整面不
/// 裁）。仅裁绘制不裁命中。
class DropletHoleClip extends SingleChildRenderObjectWidget {
  const DropletHoleClip({super.key, required this.rect, super.child});

  final ValueNotifier<Rect?> rect;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderDropletHoleClip(rect);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderDropletHoleClip renderObject,
  ) {
    renderObject.rect = rect;
  }
}

class RenderDropletHoleClip extends RenderProxyBox {
  RenderDropletHoleClip(this._rect) {
    _rect.addListener(_markNeedsPaint);
  }

  ValueNotifier<Rect?> _rect;

  set rect(ValueNotifier<Rect?> value) {
    if (identical(_rect, value)) return;
    _rect.removeListener(_markNeedsPaint);
    _rect = value;
    _rect.addListener(_markNeedsPaint);
    _markNeedsPaint();
  }

  void _markNeedsPaint() {
    if (attached) markNeedsPaint();
  }

  @override
  void detach() {
    _rect.removeListener(_markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    final hole = _rect.value;
    if (hole == null || hole.width <= 0 || hole.height <= 0) {
      super.paint(context, offset);
      return;
    }
    final base = Path()..addRect(Offset.zero & size);
    final capsule = Path()
      ..addRRect(
        RRect.fromRectAndRadius(hole, Radius.circular(hole.height / 2)),
      );
    final path = Path.combine(PathOperation.difference, base, capsule);
    context.pushClipPath(
      needsCompositing,
      offset,
      Offset.zero & size,
      path,
      super.paint,
      clipBehavior: Clip.antiAlias,
    );
  }
}


/// 仅裁剪绘制、不裁剪命中的自定义形状孔裁剪容器：真实子内容在水滴透镜内
/// 让位 shader 重画图标（paint 裁剪），但命中测试保持完整（避免点击穿透）。
class PaintOnlyHoleClip extends SingleChildRenderObjectWidget {
  const PaintOnlyHoleClip({super.key, required this.clipper, super.child});

  final CustomClipper<Path> clipper;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderPaintOnlyHoleClip(clipper);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderPaintOnlyHoleClip renderObject,
  ) {
    renderObject.clipper = clipper;
  }
}

class RenderPaintOnlyHoleClip extends RenderProxyBox {
  RenderPaintOnlyHoleClip(this._clipper);

  CustomClipper<Path> _clipper;

  set clipper(CustomClipper<Path> value) {
    if (identical(_clipper, value)) return;
    if (attached) _clipper.removeListener(_markNeedsPaint);
    _clipper = value;
    if (attached) _clipper.addListener(_markNeedsPaint);
    _markNeedsPaint();
  }

  void _markNeedsPaint() {
    if (attached) markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _clipper.addListener(_markNeedsPaint);
  }

  @override
  void detach() {
    _clipper.removeListener(_markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    context.pushClipPath(
      needsCompositing,
      offset,
      Offset.zero & size,
      _clipper.getClip(size),
      super.paint,
      clipBehavior: Clip.antiAlias,
    );
  }
}
