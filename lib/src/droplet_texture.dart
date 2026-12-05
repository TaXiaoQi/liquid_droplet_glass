import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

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
    final img = await picture.toImage(1, 1);
    picture.dispose();
    _placeholder = img;
  } catch (_) {
    // 占位图创建失败：shader 保持 null 走磨砂降级分支
  } finally {
    _placeholderPending = false;
  }
}

ui.Image? get samplerPlaceholder => _placeholder;
