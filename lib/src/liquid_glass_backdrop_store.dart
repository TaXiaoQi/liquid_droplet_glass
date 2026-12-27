import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// 共享预模糊全屏背景快照纹理：由全屏根层边界截取一次清晰图，离屏一次模糊降采样
/// 生成 GPU 常驻纹理，所有液态玻璃共用同一张底图与同一屏幕物理坐标映射域。
class LiquidGlassBackdropStore {
  LiquidGlassBackdropStore._();
  static final LiquidGlassBackdropStore instance = LiquidGlassBackdropStore._();

  ui.Image? _image;
  final List<ui.Image> _retired = <ui.Image>[];
  Size _extentPx = Size.zero;
  Offset _originPx = Offset.zero;
  final ValueNotifier<int> version = ValueNotifier<int>(0);

  Size get extentPx => _extentPx;
  Offset get originPx => _originPx;

  ui.Image? get image {
    final img = _image;
    if (img == null) return null;
    if (kDebugMode && img.debugDisposed) return null;
    return img;
  }

  BuildContext? Function()? _ctxProvider;
  Timer? _debounce;
  bool _capturing = false;
  bool _dirtyAgain = false;
  bool _started = false;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

  void start(BuildContext? Function() contextProvider) {
    _ctxProvider = contextProvider;
    if (_started) {
      scheduleRefresh(force: true);
      return;
    }
    _started = true;
    for (final ms in const [200, 600, 1200, 2500]) {
      Timer(Duration(milliseconds: ms), () => scheduleRefresh(force: true));
    }
  }

  /// 宿主在滚动/切页/抓帧更新时调用：去抖后**再延迟 2 帧**待转场与重绘落定再抓，
  /// 避免抓到转场中途的半成品/黑底。静止状态零后台抓取。
  void scheduleRefresh({bool force = false}) {
    if (force) _debounce?.cancel();
    // 非强制刷新若已有等待中的定时器不重复取消：连续滚动事件不会把去抖
    // 无限顺延，保证滚动中底图也能按节流刷新，松手后再补一帧落定
    if (!force && _debounce?.isActive == true) return;
    _debounce = Timer(Duration(milliseconds: force ? 16 : 110), () {
      unawaited(_captureOnce(force: force));
    });
  }

  static Future<void> _settleFrame() {
    final c = Completer<void>();
    WidgetsBinding.instance.addPostFrameCallback((_) => c.complete());
    WidgetsBinding.instance.scheduleFrame();
    return c.future;
  }

  Future<void> _captureOnce({required bool force}) async {
    if (_capturing) {
      _dirtyAgain = true;
      return;
    }
    final now = DateTime.now();
    if (!force && now.difference(_lastAt).inMilliseconds < 150) {
      scheduleRefresh();
      return;
    }
    _capturing = true;
    _lastAt = now;
    try {
      // 延迟 2 个渲染 tick 再抓：避开切页/转场首帧黑底与图层未落定状态
      await _settleFrame();
      await _settleFrame();
      final ctx = _ctxProvider?.call();
      if (ctx == null || !ctx.mounted) return;
      final ro = ctx.findRenderObject();
      if (ro is! RenderRepaintBoundary || !ro.attached || !ro.hasSize) return;
      if (ro.size.width < 10 || ro.size.height < 10) return;
      final view = View.maybeOf(ctx);
      if (view == null) return;

      final dpr = view.devicePixelRatio;
      final sharp = await ro.toImage(pixelRatio: dpr);
      if (sharp.width <= 0 || sharp.height <= 0) {
        sharp.dispose();
        return;
      }
      const scale = 0.5;
      final dw = (sharp.width * scale).round().clamp(16, 4096);
      final dh = (sharp.height * scale).round().clamp(16, 4096);
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      final dstRect = ui.Rect.fromLTWH(0, 0, dw.toDouble(), dh.toDouble());
      final srcRect = ui.Rect.fromLTWH(0, 0, sharp.width.toDouble(), sharp.height.toDouble());
      // 轻霜模糊：半分辨率画布 sigma 2.4（约 4.8 物理 px ≈ 1.7dp）——保留
      // 边缘折射弯折所需的细节，避免重模糊把液态玻璃糊成奶白雾面
      final lp = Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 2.4, sigmaY: 2.4);
      canvas.saveLayer(dstRect, lp);
      canvas.drawImageRect(sharp, srcRect, dstRect, Paint()..filterQuality = FilterQuality.high);
      canvas.restore();
      final blurred = rec.endRecording().toImageSync(dw, dh);
      sharp.dispose();

      final originLocal = ro.localToGlobal(Offset.zero);
      final brLocal = ro.localToGlobal(Offset(ro.size.width, ro.size.height));
      _originPx = Offset(originLocal.dx * dpr, originLocal.dy * dpr);
      _extentPx = Size(
        (brLocal.dx - originLocal.dx).abs() * dpr,
        (brLocal.dy - originLocal.dy).abs() * dpr,
      );
      final old = _image;
      _image = blurred;
      if (old != null) {
        _retired.add(old);
        while (_retired.length > 8) {
          final victim = _retired.removeAt(0);
          try { victim.dispose(); } catch (_) {}
        }
      }
      version.value = version.value + 1;
    } catch (e) {
      debugPrint('[liquid_droplet_glass] backdrop capture failed: $e');
    } finally {
      _capturing = false;
      if (_dirtyAgain) {
        _dirtyAgain = false;
        scheduleRefresh();
      }
    }
  }
}
