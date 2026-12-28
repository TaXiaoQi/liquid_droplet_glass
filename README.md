# liquid_droplet_glass

自包含的 Flutter Liquid Glass 公开库（v0.2.4）：**同一个 fragment shader（`shaders/liquid_glass.frag`）** 同时驱动通用液态玻璃面板/胶囊/卡片（`XianyuGlass`）与水滴指示器透镜（`LiquidGlassSurface(droplet: true)`）。shader 通过 `pubspec.yaml` 的 `flutter.shaders` 声明并随包内置，宿主无需手动拷贝 shader 资产。

## 公开组件与职责

| API | 说明 |
| --- | --- |
| `XianyuGlass`（别名 `LiquidGlassPanel`） | 通用液态玻璃面板/胶囊/卡片：squircle 连续曲率裁剪、边带透镜折射、色散、边缘高光、背景模糊，以及内嵌水滴透镜参数 `dropletLens: GlassDropletLens(...)`。 |
| `LiquidGlassSurface` | 水滴/mini 条/悬浮玻璃基元；`droplet: true` 时驱动水滴透镜分支（边带折射、光谱色散、图标重着色合成）。 |
| `LiquidGlassHost` | 宿主桥接单例：宿主把自身的滚动/切页/转场 `ValueNotifier`、背景帧 `GlassChromeFrameData` 与抓帧回调赋给 `LiquidGlassHost.instance`，面板即可复用宿主的过渡与帧缓存信号。 |
| `LiquidGlassBackdropStore` | 共享预模糊全屏背景快照仓库：由宿主全屏根层 `RepaintBoundary` 在**去抖后再延迟 2 帧落定**抓帧，离屏高斯模糊并降采样（sigma=16）为一张 GPU 常驻纹理，面板在 RenderObject 层直接监听 `store.version` 强制重绘换绑，避免 retained shader 层残留旧底图导致不透；所有面板与水滴通过 `uSnapTex` 共用同一张底图与同一屏幕物理坐标映射。静止时零后台抓取；历史纹理延迟多轮回收防止 GPU 在采期间释放。 |
| `GlassDropletLens` | 面板内嵌水滴透镜参数（圆心、半径、depth、band、refract、chroma、图标纹理与图标矩形）。 |
| `liquidGlassShell` / `squircleGlassPath` | 玻璃外柔光悬浮投影 + 前景 rim 精修壳（快照采样路径不采 `uImage`，外投影不会污染折射）与 squircle 裁剪路径。 |
| `PaintOnlyHoleClip` / `RenderPaintOnlyHoleClip` | 仅裁绘制不裁命中的自定义 `CustomClipper` 孔裁剪容器（底栏/顶栏水滴让位捕获图标时使用，避免裁掉点击命中）。 |
| `liquidGlassOverrideProgramFuture` | 可选外部覆盖 shader program（默认 `null`，库自动加载包内 `packages/liquid_droplet_glass/shaders/liquid_glass.frag`）。 |

## 宿主接入步骤

1. 在根层用一个全屏 `RepaintBoundary`（`GlobalKey appRootKey`）包住背景与路由子树，并在 `runApp` 前调用一次宿主桥接初始化：

```dart
void configureLiquidGlassHost() {
  final h = LiquidGlassHost.instance;
  h.globalIsDragging = globalIsDragging;
  h.globalIsScrolling = globalIsScrolling;
  h.globalIsTabSwitching = globalIsTabSwitching;
  h.globalIsTransitioning = globalIsTransitioning;
  // ...其余 ValueNotifier / 回调按宿主同名信号对接...

  // 共享预模糊快照：推荐全屏 1:1 根层边界（origin=(0,0)），内部自带 2 帧延迟抓取
  LiquidGlassBackdropStore.instance.start(() => appRootKey.currentContext);
  globalScrollTick.addListener(LiquidGlassBackdropStore.instance.scheduleRefresh);
}
```

> **为什么用共享预模糊快照而不是直接采 `uImage`？** 部分 Impeller/Vulkan 设备（如华为 NOH-AN00）在 `BackdropFilterLayer(ImageFilter.shader)` 中采样引擎实时背景纹理 `uImage` 会出现错位、条纹或奶白失效；而显式 `setImageSampler(3, ...)` 绑定的纹理采样稳定可靠。预模糊底图延迟 2 帧在转场/重绘落定后再抓，也能避免切页首帧抓到黑底。注意快照源尽量选纯净或经过 sigma=8 预模糊后的全屏边界，避免玻璃自身清晰内容自反馈。

## 基本用法

通用面板 / 胶囊：

```dart
XianyuGlass(
  radius: 28,
  refract: 12,
  chroma: 0.2,
  blurSigma: 12,
  backgroundColor: const Color(0x18FFFFFF),
  specular: 0.2,
  edgeAmount: 16,
  child: const Padding(
    padding: EdgeInsets.all(16),
    child: Text('Liquid Glass'),
  ),
)
```

水滴透镜玻璃面：

```dart
LiquidGlassSurface(
  droplet: true,
  radius: 30,
  refract: 0,
  chroma: 0.6,
  blurSigma: 0,
  backgroundColor: const Color(0x22FFFFFF),
  specular: 0.12,
  edgeAmount: 0,
  saturation: 1.0,
  dropletRefract: 14,
  dropletBand: 10,
  child: const SizedBox.expand(),
)
```

## 组合件与孔裁剪

- `LiquidDropletLens`：水滴透镜组合件（内部 `LiquidGlassSurface(droplet: true)` + `DropletEdgePainter`），覆盖静息水滴与按压/拖动放大透镜，可配 `depthEffect`/`edgeAmount`/`specular`/`dropletChroma` 覆盖默认参数。
- `DropletHoleClipper`：配合 `PaintOnlyHoleClip` 使用的水滴胶囊孔裁剪（默认消费底栏 `bottomBarDropletChannel.snapshot`，顶栏可传 `snapshot: topTabDropletChannel.snapshot`）。
