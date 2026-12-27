import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier, kDebugMode, debugPrint;
import 'package:flutter/rendering.dart';
import 'dart:ui' show ImageFilter;
import 'package:vector_math/vector_math_64.dart' as vm;

typedef CaptureRegionSyncFn = ui.Image? Function(RenderRepaintBoundary box, double dpr, {Rect? region});

/// Neutral chrome frame data contract (no host imports).
abstract class GlassChromeFrameData {
  ui.Image get image;
  double get dpr;
  Size get logicalSize;
  Rect? get region;
}

/// Host environment bridge: allows the full liquid glass panel renderer to live
/// inside this standalone package while listening to host ValueNotifiers and
/// callbacks wired by the host app once at startup.
class LiquidGlassHost {
  LiquidGlassHost._();
  static final LiquidGlassHost instance = LiquidGlassHost._();

  static bool defaultBool() => false;
  ValueNotifier<bool> globalIsDragging = ValueNotifier<bool>(false);
  ValueNotifier<bool> globalIsScrolling = ValueNotifier<bool>(false);
  ValueNotifier<bool> globalIsTabSwitching = ValueNotifier<bool>(false);
  ValueNotifier<bool> globalIsTransitioning = ValueNotifier<bool>(false);
  ValueNotifier<bool> globalModalOpen = ValueNotifier<bool>(false);
  ValueNotifier<int> globalScrollTick = ValueNotifier<int>(0);
  ValueNotifier<double> globalScrollOffset = ValueNotifier<double>(0.0);
  ValueNotifier<bool> globalSnapshotReady = ValueNotifier<bool>(false);

  ValueListenable<GlassChromeFrameData?> chromeGlassFrame = ValueNotifier<GlassChromeFrameData?>(null);
  ui.Image? Function() globalGlassSnapshotGetter = () => null;
  double Function() globalGlassSnapshotDprGetter = () => 0.0;
  void Function(RenderBox) onRegisterChromeFace = (_) {};
  void Function(RenderBox) onUnregisterChromeFace = (_) {};
  Offset? Function(RenderBox) onChromeFaceStaticOrigin = (_) => null;
  CaptureRegionSyncFn? onCaptureRegionSync;
}


void registerChromeFace(RenderBox face) => LiquidGlassHost.instance.onRegisterChromeFace(face);
void unregisterChromeFace(RenderBox face) => LiquidGlassHost.instance.onUnregisterChromeFace(face);
Offset? chromeFaceStaticOrigin(RenderBox face) => LiquidGlassHost.instance.onChromeFaceStaticOrigin(face);
ui.Image? captureRegionSync(RenderRepaintBoundary box, double dpr, {Rect? region}) =>
    LiquidGlassHost.instance.onCaptureRegionSync?.call(box, dpr, region: region);

class GlassAppLog {
  static void warn(String category, String message) => debugPrint('[glass:$category] $message');
  static void debug(String category, String message) => debugPrint('[glass:$category] $message');
}

bool imageAlive(ui.Image? image) =>
    image != null && (!kDebugMode || !image.debugDisposed);

void disposeImageSafe(ui.Image? image) {
  if (image == null) return;
  try {
    image.dispose();
  } catch (_) {}
}

final Map<String, ImageFilter> _cheapBlurCache = <String, ImageFilter>{};

int _resolveBlurDownscale(double sigma) {
  if (sigma >= 20) return 4;
  if (sigma >= 10) return 2;
  return 1;
}

ImageFilter cheapBackdropBlur(double sigma, {int? downscale}) {
  final d = downscale ?? _resolveBlurDownscale(sigma);
  final key = '$sigma/$d';
  final hit = _cheapBlurCache[key];
  if (hit != null) return hit;
  if (_cheapBlurCache.length > 64) _cheapBlurCache.clear();
  return _cheapBlurCache[key] = _composeCheapBlur(sigma, d);
}

ImageFilter cheapBackdropBlurFresh(double sigma, {int? downscale}) =>
    _composeCheapBlur(sigma, downscale ?? _resolveBlurDownscale(sigma));

ImageFilter _composeCheapBlur(double sigma, int downscale) {
  final d = downscale.toDouble();
  return ImageFilter.compose(
    outer: ImageFilter.matrix(vm.Matrix4.diagonal3Values(d, d, 1).storage),
    inner: ImageFilter.compose(
      outer: ImageFilter.blur(sigmaX: sigma / d, sigmaY: sigma / d),
      inner: ImageFilter.matrix(
        vm.Matrix4.diagonal3Values(1 / d, 1 / d, 1).storage,
      ),
    ),
  );
}
