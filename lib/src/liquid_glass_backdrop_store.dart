import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'liquid_glass_host.dart';

/// 共享预模糊全屏背景快照纹理：由纯页面内容边界截取一次轻模糊底图，离屏
/// 生成 GPU 常驻纹理，所有液态玻璃共用同一张底图与屏幕物理坐标映射域。
///
/// 滚动中底图通过 `originPx` 按实时滚动偏移做逐帧平移补偿：面板每帧以屏幕
/// 物理坐标采样，采样点在快照里的位置随滚动偏移连续移动，因此即使新快照
/// 每 100~200ms 才异步抓取一次，玻璃内折射内容仍以渲染帧率平滑滚动而不是
/// 一格一格跳。滚动位移超过阈值时自动触发新快照抓取消耗偏移量。
class LiquidGlassBackdropStore {
  LiquidGlassBackdropStore._();
  static final LiquidGlassBackdropStore instance = LiquidGlassBackdropStore._();

  ui.Image? _image;
  final List<ui.Image> _retired = <ui.Image>[];
  Size _extentPx = Size.zero;
  Offset _originPx = Offset.zero;
  double _capturedScroll = 0.0;
  double _dpr = 1.0;
  ValueNotifier<double>? _scrollNotifier;
  final ValueNotifier<int> version = ValueNotifier<int>(0);

  Size get extentPx => _extentPx;

  /// 补偿了实时滚动位移后的快照原点（物理 px）：screenPos 减去该原点再除以
  /// extent 得到的 UV 对应内容在旧快照里的真实位置，随滚动逐帧连续变化。
  Offset get originPx {
    _ensureScrollListener();
    final s = LiquidGlassHost.instance.globalScrollOffset.value;
    final shiftPx = (s - _capturedScroll) * _dpr;
    return Offset(_originPx.dx, _originPx.dy - shiftPx);
  }

  ui.Image? get image {
    final img = _image;
    if (img == null) return null;
    if (kDebugMode && img.debugDisposed) return null;
    return img;
  }

  void _ensureScrollListener() {
    final cur = LiquidGlassHost.instance.globalScrollOffset;
    if (identical(_scrollNotifier, cur)) return;
    _scrollNotifier?.removeListener(_onScrollOffsetChanged);
    _scrollNotifier = cur;
    cur.addListener(_onScrollOffsetChanged);
  }

  void _onScrollOffsetChanged() {
    if ((_scrollNotifier?.value ?? _capturedScroll) - _capturedScroll > 110 ||
        _capturedScroll - (_scrollNotifier?.value ?? _capturedScroll) > 110) {
      scheduleRefresh();
    }
  }

  BuildContext? Function()? _ctxProvider;
  Timer? _debounce;
  bool _capturing = false;
  bool _dirtyAgain = false;
  bool _started = false;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

  void start(BuildContext? Function() contextProvider) {
    _ctxProvider = contextProvider;
    _ensureScrollListener();
    if (_started) {
      scheduleRefresh(force: true);
      return;
    }
    _started = true;
    for (final ms in const [200, 600, 1200, 2500]) {
      Timer(Duration(milliseconds: ms), () => scheduleRefresh(force: true));
    }
  }

  void scheduleRefresh({bool force = false}) {
    if (force) _debounce?.cancel();
    // 非强制刷新若已有等待中的定时器不重复取消：连续滚动事件不会把去抖
    // 无限顺延，保证滚动中底图也能按节流刷新，松手后再补一帧落定
    if (!force && _debounce?.isActive == true) return;
    _debounce = Timer(Duration(milliseconds: force ? 16 : 80), () {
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
    if (!force && now.difference(_lastAt).inMilliseconds < 130) {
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
      // 在 toImage 构造场景前记下当前滚动偏移：该快照内容对应这一滚动位置
      final scrollAtCapture = LiquidGlassHost.instance.globalScrollOffset.value;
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
      final lp = Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 2.4, sigmaY: 2.4);
      canvas.saveLayer(dstRect, lp);
      canvas.drawImageRect(sharp, srcRect, dstRect, Paint()..filterQuality = FilterQuality.high);
      canvas.restore();
      final blurred = rec.endRecording().toImageSync(dw, dh);
      sharp.dispose();

      final originLocal = ro.localToGlobal(Offset.zero);
      final brLocal = ro.localToGlobal(Offset(ro.size.width, ro.size.height));
      _dpr = dpr;
      _capturedScroll = scrollAtCapture;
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
