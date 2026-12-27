# liquid_droplet_glass

自包含的 Flutter Liquid Glass 公开库（v0.2.0）：**同一套底层渲染器、同一个 fragment shader** 同时驱动通用液态玻璃面板/胶囊/卡片与水滴指示器透镜。无需宿主注入 shader，也不依赖任何宿主业务代码。

## 公开组件与职责

| API | 说明 |
| --- | --- |
| `LiquidGlassPanel` | 通用液态玻璃面板/胶囊/卡片组件：背景折射、色散、边缘高光、背景模糊，连续曲率（squircle）裁剪子内容；支持纯参数传入 chrome/转场缓存帧与交叉淡变。 |
| `LiquidGlassSurface` | 水滴/mini 条/悬浮玻璃基元（原有构造参数全部向后兼容），`droplet: true` 时驱动水滴透镜分支；内部与 `LiquidGlassPanel` 共用 `RenderLiquidGlass`。 |
| `RenderLiquidGlass` / `LiquidGlassRenderBox` | 公开库唯一的液态玻璃底层 `RenderObject` 及其轻量 Widget 封装：集中管理 uniform 槽位（0..54）、sampler 槽位（0 `uImage`、1 `uIconTex`、2 `uPageTex`、3 `uSnapTex`）、模糊层与 shader 层。 |
| `GlassDropletLens` | 面板内嵌水滴透镜参数（圆心、半径、depth、band、refract、chroma、图标纹理与图标矩形）。 |
| `LiquidDropletLens` / `DropletOverlayHost` / `LiquidDropletTabIndicator` | 原水滴指示器透镜、悬浮层宿主与标签栏水滴指示器 API，行为保持不变。 |
| `liquidGlassShell` | 纯前景 rim 精修壳（顶部泛光、左上高光弧、纵向渐变 rim 描边），作为内容之上的前景 CustomPaint 图层，不遮挡背景采样。 |
| `liquidGlassOverrideProgramFuture` | 可选外部覆盖（默认 `null`）。保留向后兼容；不设置时库自动懒加载内置 shader 单例。 |

## 快速开始

通用面板 / 胶囊 / 卡片：

```dart
LiquidGlassPanel(
  radius: 28,
  refract: 12,
  chroma: 0.2,
  blurSigma: 12,
  backgroundColor: const Color(0x18FFFFFF),
  specular: 0.2,
  edgeAmount: 16,
  // 业务预算降级可传 solidOnly: true；转场静默可传 transientStaticMode / skipLiveBlur
  child: const Padding(
    padding: EdgeInsets.all(16),
    child: Text('Liquid Glass'),
  ),
)
```

面板内嵌水滴透镜（如底栏选中项放大）：

```dart
LiquidGlassPanel(
  radius: 32,
  blurSigma: 10,
  dropletLens: GlassDropletLens(
    center: lensCenter,
    radius: 30,
    depth: 0.6,
    band: 10,
    refract: 14,
    chroma: 0.4,
    iconImage: tabRowImage,
    iconOrigin: tabRowOrigin,
    iconSize: tabRowSize,
  ),
  child: tabBarRow,
)
```

原水滴透镜 / 悬浮层 / 标签栏指示器（也可直接用开箱组合件 `DropletTabBarPill`）：

```dart
// 1) 开箱即用 Tab 水滴指示器组合件（TabController 驱动）
DropletTabBarPill(
  controller: tabController,
  tabs: const [Tab(text: '音乐'), Tab(text: '视频'), Tab(text: '直播')],
)

// 2) 自定义底栏内嵌 LiquidDropletTabIndicator（channel 为 null 时树内渲染；
//    传 topTabDropletChannel 时在顶层挂 DropletOverlayHost 做跨边界放大）
Stack(
  children: [
    RepaintBoundary(key: contentKey, child: tabBarRow),
    Positioned.fill(
      child: LiquidDropletTabIndicator(
        controller: tabController,
        barHeight: 48,
        contentCaptureKey: contentKey,
        dropletRectOut: dropletRect,
      ),
    ),
  ],
)

// 3) 顶层悬浮水滴宿主：消费 channel 中的快照与栏内容纹理
DropletOverlayHost(channel: topTabDropletChannel)

// 4) 裸水滴透镜渲染入口（自有管线/自定义捕捉纹理时直接使用）
LiquidDropletLens(
  radius: 28,
  press: pressAnimation, // 0..1
  depth: depthAnim,      // 0=静息，>0 按压透镜放大深度
  band: 12,
  refract: 14,
  chroma: 0.5,
  isDark: isDark,
  iconImage: capturedTexture?.image,
  iconOrigin: capturedTexture?.rect.topLeft ?? Offset.zero,
  iconSize: capturedTexture?.rect.size ?? Size.zero,
)
```

水滴特性：透镜全表面放大折射、边带折射（随按压 10→30dp）、7 谱色散与缘外溢月牙带、栏内容纹理 1:1 原位合成（图标文字恒清晰）、tint 亮度自适应反色、rim 高光与弹簧拖拽跟手（位置 420/25.4、形变 620/22.9）。

可选前景高光壳：

```dart
liquidGlassShell(
  context,
  radius: 28,
  child: LiquidGlassPanel(radius: 28, child: content),
)
```

## Shader 单源与自动加载

- 唯一 shader 源：`shaders/liquid_glass.frag`（原 `xianyu_liquid.frag` 已中性化重命名，uniform 槽位 0..54 与 sampler 顺序未变）。
- 在 `pubspec.yaml` 中通过 **`flutter.shaders`** 声明：

  ```yaml
  flutter:
    shaders:
      - shaders/liquid_glass.frag
  ```

  Flutter 构建管线会用 `impellerc` 将该 GLSL 编译为 IPLR 二进制；仅放进 `flutter.assets` 会原样拷贝未编译 GLSL，导致 `FragmentProgram.fromAsset` 报 `Payload does not have valid identifier`。
- 宿主侧加载的精确资产 key 为：

  `packages/liquid_droplet_glass/shaders/liquid_glass.frag`

- `loadLiquidGlassProgram()` 维护懒加载单例 `Future<ui.FragmentProgram>`，所有玻璃组件共享同一个 `FragmentProgram`，每个组件只创建独立 `FragmentShader` 实例。若外部设置了 `liquidGlassOverrideProgramFuture`，优先使用该覆盖 Future。

## 性能与兼容性设计

- **零常驻空转 Ticker**：`LiquidGlassPanel` 与统一 `RenderObject` 不创建常驻动画；`LiquidGlassSurface` 仅监听 `DropletAmbience.scrollTick` 并用 `TickerMode` 门控，隐藏（400ms 未绘制）实例不被全局滚动信号唤醒重绘。
- **ImageFilter 缓存**：shader filter 与降采样模糊 filter 均按参数缓存复用；`blurSigma <= 0.05`、`skipBlur` 或 `solidOnly` 时不 push 模糊 `BackdropFilterLayer`（显式 2x downscale 矩阵降采样模糊）。
- **纹理兜底**：sampler 0 由引擎绑定；sampler 1/2/3 永远绑定非空纹理（缺失时使用共享 1×1 占位图 `ensureSamplerPlaceholder()`），杜绝 Impeller `missing a sampler uniform`。
- **快照非 backdrop**：`snapshotImage` 有效且非 `solidOnly` 时，`uSnapOn=1`，shader 通过非 backdrop 的 `ImageFilterLayer` 绘制，不物化实时 backdrop；chrome 静态缓存帧直接 `drawImageRect` 裁剪并与实时层交叉淡变。
- **环境容错**：非 Impeller / 不支持 `ImageFilter.shader` 的环境下，`LiquidGlassSurface` 回退单层 `BackdropFilter` 磨砂，面板回退安全 tint；`ImageFilter.shader` 抛 `UnsupportedError` 时被捕获降级，不产生未捕获异常。

## 测试

```bash
flutter pub get
flutter analyze
flutter test
```
