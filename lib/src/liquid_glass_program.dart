import 'dart:ui' as ui;

/// 包内唯一液态玻璃 shader 的 Flutter 资产 key（与 pubspec assets 声明对应）。
const String liquidGlassShaderAssetKey =
    'packages/liquid_droplet_glass/shaders/liquid_glass.frag';

/// 可选的外部 shader 程序覆盖：保留向后兼容，默认 `null` 时包自行加载内置
/// shader，无需宿主注入。若宿主显式赋值，所有玻璃组件优先使用该 Future。
Future<ui.FragmentProgram>? liquidGlassOverrideProgramFuture;

Future<ui.FragmentProgram>? _defaultProgramFuture;

/// 加载共享的 [ui.FragmentProgram] 懒加载单例：所有玻璃组件复用同一个编译
/// 程序，再各自创建独立 [ui.FragmentShader] 实例绑定各自的 uniform/纹理。
Future<ui.FragmentProgram> loadLiquidGlassProgram() {
  final override = liquidGlassOverrideProgramFuture;
  if (override != null) return override;
  return _defaultProgramFuture ??= ui.FragmentProgram.fromAsset(
    liquidGlassShaderAssetKey,
  );
}
