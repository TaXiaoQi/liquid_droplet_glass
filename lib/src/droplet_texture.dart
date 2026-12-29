import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:vector_math/vector_math_64.dart' as vmath;

/// 栏内容捕获纹理：对内容行（图标+文字）的 RepaintBoundary 低频 toImage
/// 产物。喂给水滴透镜 shader 采样器 1 —— 嵌套 backdrop 采不到栏面图标，
/// 水滴内「折射整个栏」必须显式喂纹理（采样器 2 的页面纹理同型）。
class DropletTexture {
  const DropletTexture({required this.image, required this.rect});

  /// 捕获图（pixelRatio = 视图 dpr，透明底、预乘 alpha）
  final ui.Image image;

  /// 捕获区域（逻辑屏幕坐标，localToGlobal 系）
  final Rect rect;
}

ui.Image? _placeholder;
bool _placeholderPending = false;

/// ImageFilter.shader 的引擎校验（ReusableFragmentShader::
/// ValidateImageFilter）要求索引 ≥1 的采样器在创建滤镜前已绑定（索引 0
/// 由引擎绑 backdrop 输入）。内容纹理未捕获时绑定 1×1 透明占位图，保证
/// 采样器 1/2 永不为 null——漏绑会抛 "missing a sampler uniform"（shader
/// 侧 uIconOn=0 时从不采样该纹理，占位图无视觉副作用）。
Future<void> ensureSamplerPlaceholder() async {
  if (_placeholder != null || _placeholderPending) return;
  _placeholderPending = true;
  try {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 1, 1),
      Paint()..color = const Color(0x00000000),
    );
    final picture = recorder.endRecording();
    // toImageSync（纹理驻留 GPU，立即返回句柄）：toImage 读回型在部分
    // Impeller 设备上静默失败（宿主真机实证，三次红屏的共同土壤），
    // 失败即占位图恒 null → 采样器兜底链断、shader 门异常
    final img = picture.toImageSync(1, 1);
    picture.dispose();
    _placeholder = img;
  } catch (_) {
    // 占位图创建失败：shader 保持 null 走磨砂降级分支
  } finally {
    _placeholderPending = false;
  }
}

ui.Image? get samplerPlaceholder => _placeholder;

/// RepaintBoundary 同步抓帧（Scene.toImageSync，纹理驻留 GPU）：
/// RenderRepaintBoundary.toImage（读回型）在部分 Impeller 设备上静默
/// 失败（宿主真机实证），且逐次 GPU 读回贵一个量级。与宿主 chrome
/// 缓存帧链路的 captureRegionSync 同构：updateSubtreeNeedsAddToScene
/// 保证场景树最新、addToScene 无条件执行（空场景 toImageSync 产出全
/// 黑帧）、帧末 dispose scene
ui.Image? captureBoundarySync(RenderRepaintBoundary box, double dpr) {
  // 必须用 layer 而非 debugLayer：debugLayer 只在 assert 内赋值，
  // release/profile 恒 null（框架 object.dart debugLayer 实现），走这里
  // 的抓帧在正式包全灭、水滴整体消失（2026/12/25 release 排查实证）
  // ignore: invalid_use_of_protected_member
  final layer = box.layer;
  if (layer is! OffsetLayer || !box.attached) return null;
  final w = (box.size.width * dpr).round();
  final h = (box.size.height * dpr).round();
  if (w <= 0 || h <= 0) return null;
  layer.updateSubtreeNeedsAddToScene();
  final builder = ui.SceneBuilder();
  try {
    builder.pushTransform(vmath.Matrix4.diagonal3Values(dpr, dpr, 1).storage);
    // OffsetLayer.addToScene 内部会 pushOffset(layer.offset)（相对父层的全局
    // 场景坐标）。必须先 pushOffset(-layer.offset) 抵消，否则位于屏幕中下部
    // 的边界（如顶栏分段栏 y≈120）内容被画到纹理坐标 (0, 120*dpr) 处——
    // 纹理高度只有控件高（≈45*dpr），内容全部落到画布外，抓到一张全透明空图，
    // 透镜 compositeIcon 画不出任何标签/图标（只剩开孔后的空泡）。
    builder.pushOffset(-layer.offset.dx, -layer.offset.dy);
    layer.addToScene(builder);
    builder.pop();
    builder.pop();
    final scene = builder.build();
    try {
      return scene.toImageSync(w, h);
    } finally {
      scene.dispose();
    }
  } catch (_) {
    return null;
  }
}
