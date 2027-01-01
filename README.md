# liquid_droplet_glass

自包含的 Flutter 液态玻璃（Liquid Glass）与水滴透镜组件库（v0.3.0）。所有玻璃面板与水滴透镜共用同一个内置 fragment shader（`shaders/liquid_glass.frag`，已通过 `flutter.shaders` 声明随包自动编译），默认走 **GPU 实时 `uImage` 背景采样**（`ImageFilter.shader` 合成期直接折射实时背景，滚动跟手、无需定时截屏）。

## 效果图

> 以下图片均在 Impeller GPU 真机渲染环境下抓取（非测试环境静态降级图）。

| 通用液态面板与胶囊 | 水滴透镜（静息 → 按压 → 放大）与分段胶囊 |
| --- | --- |
| ![液态玻璃面板效果图](doc/screenshots/liquid_glass_panels.png) | ![水滴透镜效果图](doc/screenshots/droplet_lens.png) |

---

## 特性一览

- **单 shader 多形态**：通用 squircle 液态卡片、悬浮胶囊/底栏、水滴透镜共用同一着色器，参数风格统一。
- **实时背景采样**：`ImageFilter.shader` 在合成期直接采样实时 `uImage` backdrop，列表滚动/跟手拖动连续折射，不冻结成静态缓存帧。
- **水滴透镜完整链路**：`LiquidDropletLens`（凸透镜放大 + 边带折射 + 色散 + 标签 1:1 纹理合成 + `DropletEdgePainter` rim 高光）与 `DropletOverlayHost` 顶层水滴渲染（按压可鼓出胶囊/底栏边缘）。
- **多层工作模式**：从「一行接入的现成分段胶囊 `DropletTabBarPill`」到「带顶层通道和孔裁剪的 `standaloneOverlay` 水滴」按需选用。
- **自适应兜底**：当设备或引擎不支持 `ImageFilter.shader`、或处于不安全的 `saveLayer` 半透明窗口时，自动回退为普通 blur + tint 磨砂观感，不黑屏、不丢内容。
- **自动初始化**：`XianyuGlass` / `LiquidGlassPanel` 已内置 shader 采样器占位纹理初始化，单独引入本包即可直接使用，**不需要在 `main()` 手动调用预热函数**。

---

## 环境要求

- Dart `>=3.5.0 <4.0.0`，Flutter `>=3.24.0`。
- 建议开启 **Impeller**（Android / iOS / Windows 新版本默认即 Impeller）以获得完整实时 `ImageFilter.shader` 折射表现。
- 无头测试环境注意：`flutter test` 使用的软件光栅器不支持 `ImageFilter.shader`，组件会自动走 blur 兜底。因此单元测试适合断言组件挂载与交互，真实折射效果请在真 GPU 环境（手机或桌面 App）查看。

## 安装

本包当前 `publish_to: none`（不发布到 pub.dev），通过 Git 或本地路径依赖：

```yaml
dependencies:
  liquid_droplet_glass:
    git:
      url: https://github.com/TaXiaoQi/liquid_droplet_glass.git
      # ref: v0.3.0  # 建议固定 tag 或 commit
```

本地联调也可以直接：

```yaml
dependencies:
  liquid_droplet_glass:
    path: ../liquid_droplet_glass
```

着色器 `shaders/liquid_glass.frag` 已在包内 `flutter.shaders` 声明，宿主工程无需额外配置 shader 资产。

## 最小可运行示例（玻璃面板）

**关键原则：液态玻璃底下必须有绘制内容。** 玻璃通过实时 backdrop 采样它**下层**绘制的内容来折射——如果底下是空白透明区域，看到的就只是 tint 底色。

```dart
import 'package:flutter/material.dart';
import 'package:liquid_droplet_glass/liquid_droplet_glass.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            // 1) 玻璃下层：图片 / 渐变 / 列表内容
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFFF5E7E), Color(0xFFFFB340), Color(0xFF38D9FF)],
                ),
              ),
            ),
            // 2) 玻璃上层：放在 Stack 上层或 Positioned 中
            const Center(
              child: SizedBox(
                width: 300,
                height: 180,
                child: LiquidGlassPanel(
                  radius: 32,
                  refract: 30,                // 边带折射强度（逻辑 px 量级）
                  chroma: 0.6,                // 色散强度
                  blurSigma: 6,               // 模糊基底
                  backgroundColor: Color(0x22FFFFFF),
                  specular: 0.65,             // 高光强度
                  edgeAmount: 22,             // 边缘光学带厚度
                  saturation: 1.4,
                  alwaysLive: true,           // 纯独立场景推荐开启：全程实时液态渲染
                  child: Center(
                    child: Text('Liquid Glass', style: TextStyle(color: Colors.white, fontSize: 22)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
```

`LiquidGlassPanel` 是 `XianyuGlass` 的中性别名（`typedef LiquidGlassPanel = XianyuGlass`），两者等价、参数完全一致。

---

## 核心组件与用法

### 1. `LiquidGlassPanel` / `XianyuGlass`（通用液态面板）

适合卡片、悬浮工具条、播放迷你条底、顶栏胶囊等。

| 参数 | 类型（默认值） | 说明 |
| --- | --- | --- |
| `radius` | `double`（必填） | squircle 圆角半径 |
| `refract` | `double`（必填） | 边带折射量（一般 20–56；越大边缘弯曲越明显） |
| `chroma` | `double`（必填） | 色散强度（一般 0.3–1.8） |
| `blurSigma` | `double`（必填） | 模糊基底 sigma（一般 3–10） |
| `backgroundColor` | `Color`（必填） | 玻璃 tint 底色（建议用带 alpha 的浅白/深色） |
| `specular` | `double`（必填） | 镜面高光（一般 0.5–0.9） |
| `edgeAmount` | `double`（必填） | 边带宽度（一般 14–30） |
| `child` | `Widget`（必填） | 面板内容（放在液态面之上） |
| `saturation` | `double`（`1.0`） | 背景饱和度增益 |
| `depthEffect` | `double`（`0.0`） | 表面纵深折射感（0–0.4） |
| `alwaysLive` | `bool`（`false`） | `true`：全程实时液态渲染，不走首烘/冻结帧；独立场景、普通页内卡片推荐传 `true` |
| `freshBackdrop` | `bool`（`false`） | 强制使用未降采样的新 backdrop（画质优先） |
| `useChromeFrame` | `bool`（`false`） | 宿主转场缓存帧保护（仅供底栏/常驻顶栏等 chrome 组件在接入 `LiquidGlassHost` 后使用，普通页内卡片不要开） |
| `dropletLens` | `GlassDropletLens?`（`null`） | 可选的内嵌水滴透镜参数（底栏液态透镜等高级场景） |

### 2. `DropletTabBarPill`（现成的水滴分段胶囊，最省事）

把 TabBar、玻璃胶囊底、水滴指示器打包好的组件。`TabController` 由调用方创建并负责释放。

**简单模式（不传 `channel`）**：零接线直接放进底部或顶部。

```dart
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Text('当前 index = ${_tab.index}'),
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: DropletTabBarPill(
          controller: _tab,
          accentColor: const Color(0xFFFF5252), // 水滴选中标签强调色
          tabs: const [Tab(text: '单曲'), Tab(text: '歌单'), Tab(text: '专辑')],
        ),
      ),
    );
  }
}
```

`DropletTabBarPill` 可选参数：`height`（默认 `48`）、`channel`（默认 `null` 纯树内渲染）、`accentColor`、`blurSigma`（默认 `10`）、`fill`（胶囊底色，默认按深浅色主题自适应）。

### 3. `DropletOverlayChannel` + `DropletOverlayHost`（顶层液态水滴）

当希望**按住或拖动分段标签时，水滴能放大并鼓出胶囊边缘、折射上方内容**时，给 `DropletTabBarPill`（或直接给 `LiquidDropletTabIndicator`）传一个 `channel`，并在应用顶层挂一个 `DropletOverlayHost` 消费同一个通道。

- `DropletOverlayChannel` 自己创建的要自己释放（`State.dispose` 中调用 `channel.dispose()`）；库内也提供共享单例 `bottomBarDropletChannel` 和 `topTabDropletChannel`（全局单例不要 `dispose`）。
- 顶层 `DropletOverlayHost` 放在能覆盖全屏的 `Stack` 里（它的水滴坐标是屏幕全局逻辑坐标）。

```dart
// 在顶层 StatefulWidget 中：
late final DropletOverlayChannel _channel = DropletOverlayChannel();

@override
void dispose() {
  _channel.dispose();
  super.dispose();
}

@override
Widget build(BuildContext context) {
  return MaterialApp(
    builder: (context, child) => Stack(
      fit: StackFit.expand,
      children: [
        child ?? const SizedBox.shrink(),
        Positioned.fill(
          child: DropletOverlayHost(channel: _channel),
        ),
      ],
    ),
    home: Scaffold(
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(24),
        child: DropletTabBarPill(
          controller: _tab,
          channel: _channel, // 传入同一通道即启用全功能模式
          tabs: const [Tab(text: '单曲'), Tab(text: '歌单'), Tab(text: '专辑')],
        ),
      ),
    ),
  );
}
```

### 4. `LiquidDropletTabIndicator` 的 `standaloneOverlay` 模式

如果要把水滴放到页面顶层 Overlay（例如顶栏分段条、TabBar 上方叠多个互不干扰的分段胶囊），可以直接用 `standaloneOverlay: true`——它会为**当前这个指示器**内部挂一个独立的顶层水滴宿主，静息与按压、拖拽连续，多实例互不抢通道；页面被 push 覆盖或 `TickerMode` 关闭时会自动隐藏。

典型结构（叠在自定义 TabBar 上，自带 `TabBar` 指示器设为透明）：

```dart
Stack(
  children: [
    PaintOnlyHoleClip(
      clipper: DropletHoleClipper(
        contentKey: contentKey,
        barKey: barKey,
        active: true,
        snapshot: channel.snapshot, // 按需传对应通道快照
      ),
      child: RepaintBoundary(
        key: contentKey,
        child: TabBar(controller: tabController, tabs: tabs),
      ),
    ),
    Positioned.fill(
      child: LiquidDropletTabIndicator(
        controller: tabController,
        barHeight: 48,
        channel: channel,
        contentCaptureKey: contentKey,
        standaloneOverlay: true,
        accentColor: accentColor, // 不传则用 Theme primary
      ),
    ),
  ],
)
```

相关孔裁剪工具：

- `DropletHoleClip(rect: valueNotifier, child: ...)`：直接按实时水滴矩形挖孔（仅裁绘制，不影响命中）。
- `DropletHoleClipper(contentKey:..., barKey:..., active:..., snapshot:...)` / `PaintOnlyHoleClip`：按通道快照与 TabBar 区域裁剪，内部做双点 `globalToLocal` 换算，兼容宿主的 `FittedBox` / 全局 `uiScale` 缩放。

### 5. `LiquidDropletLens` / `LiquidGlassSurface(droplet: true)`（纯水滴透镜）

- `LiquidDropletLens`：`LiquidGlassSurface(droplet: true)` + `DropletEdgePainter` 的组合件，单一管线，静息和按压放大只由 `depth` / `press` 驱动：
  - `depth == 0`：静息胶囊（零放大，恒定边带折射）。
  - `depth > 0`（0–1）：按压/拖拽凸透镜深度（全表面放大 + 边带增强）。
  - 常用参数：`radius`（胶囊取短边一半）、`press`（0–1）、`depth`（0–1）、`band`、`refract`、`chroma`、`isDark`、`tintInvert`（默认 `true`，按折射内容亮度自动反色 tint）。
  - 经验配方（直径 `d`）：`band = d * (10 + 20 * depth) / 56`，`refract = d * 14 / 56 * 1.25`。
- `LiquidGlassSurface`：更底层的玻璃面组件，除了常规玻璃参数（与 `LiquidGlassPanel` 同名必填项 + `saturation`），还支持 `droplet: true`（开启水滴透镜分支，可传 `dropletDepth` / `dropletBand` / `dropletRefract` / `dropletChroma` / `dropletGapBand` / `iconImage` 等）以及 `degraded`（当外层有透明度 <1 的 `saveLayer` 时传 `true` 主动切磨砂，防止黑底）。

### 6. `LiquidGlassHost`（可选的宿主桥，一般不用管）

普通开发者**无需配置** `LiquidGlassHost`，包开箱即用。它只服务于需要深度联动的宿主壳（例如自带全局手势状态机或 chrome 缓存帧管线的宿主）：

- `LiquidGlassHost.instance.globalIsScrolling` / `globalIsTransitioning` / `globalIsTabSwitching`：宿主可以注入 `ValueNotifier<bool>` 状态，面板据此在滚动/转场期间协调缓存帧与采样降级。
- `chromeGlassFrame`（`ValueListenable<GlassChromeFrameData?>`）与 `onCaptureRegionSync`：仅在需要 chrome 帧缓存保护时绑定；页内普通面板保持 `useChromeFrame: false`。

### 7. 其他辅助导出

- `squircleGlassPath(rect, radius, {radiusScale})` / `liquidGlassShell(...)`：squircle 路径与外柔光壳工具。
- `cheapBackdropBlur(sigma)`：大半径模糊时的降采样优化 ImageFilter。
- `DropletOverlaySnapshot` / `DropletOverlayChannelRegistry`：自定义水滴宿主编排的数据契约。

---

## 性能与注意事项

1. **不要用半透明 `Opacity` 包住液态面板**：shader backdrop 在 `saveLayer` 内采样容易黑底。需要透明淡入时请用面板自身的 `child` 淡入或等待落定；若必须在半透明窗口渲染，使用 `LiquidGlassSurface(degraded: true)`。
2. **`alwaysLive` 与首烘模式的选择**：独立卡片/悬浮胶囊建议 `alwaysLive: true`（稳定实时液态）；常驻底栏等带复杂宿主缓存联动的场景可保持默认并在宿主桥接滚动状态。
3. **避免一层玻璃叠一层玻璃无限嵌套**：水滴组件已在 v0.3.0 去掉静息态内部重复的 `BackdropFilter`（静息用极轻玻璃底 + rim，按下才交给顶层透镜），自定义多层叠加时也遵循这一原则。
4. **生命周期**：外部传入的 `TabController`、自建的 `DropletOverlayChannel` 均由创建方在 `dispose()` 释放；库内部订阅在卸载时会清理（若卸载前 `TabController` 已被外部提前销毁，内部判空也不会抛空指针）。

## 运行本仓示例

仓库的 `example/lib/main.dart` 是一个双页可切换展示台（「玻璃面板」+「水滴透镜」含 3 档深度对比和底部水滴胶囊）。`example/` 仅入库了 `pubspec.yaml` 与 `lib/main.dart`，首次运行先为所用平台生成壳工程：

```bash
cd example
flutter create --platforms=android,windows .
flutter pub get
flutter run          # 在已连接手机或桌面设备上运行
```

---

## v0.3.0 更新记录

<details>
<summary>点击展开 v0.3.0 修复明细</summary>

- **顶栏面板首帧即液态**：去掉 `_solidOnly` 首烘验证门控，新 push 页面顶栏胶囊首帧即实时液态折射，不再先闪磨砂白兜底。
- **水滴静息防灰饼盖字**：`LiquidDropletTabIndicator` 静息态不再在 TabBar 内嵌套第二层 `BackdropFilter`，改用轻玻璃底 + rim 高光叠在真实标签上方；按压/拖拽 `liquid` 态才交给顶层透镜并开孔裁切。
- **纵向中心锚定**：顶栏水滴快照 `rect` 纵向中心锚定 `contentCaptureKey` 屏幕视觉中心，横向经 `localToGlobal` 双点变换，消除与标签中心偏上约 10px 的偏差，并吸收 `FittedBox` / `uiScale` 缩放。
- **`captureBoundarySync` 原点修复**：先 `pushOffset(-layer.offset.dx, -layer.offset.dy)` 抵消父层平移，保证捕获纹理与原边界逐像素对齐。
- **`standaloneOverlay` 独立顶层水滴**：支持一页多个分段胶囊独立通道、顶层 `LiquidDropletLens` + `DropletEdgePainter` 实时渲染与 `compositeIcon` 重着色；页面被覆盖/切后台自动隐藏。
- **实时 `uImage` 滚动采样**：滚动中不切静态缓存帧，由合成器逐帧连续采样。
- **坐标与参数缩放兼容**：透镜折射参数乘视觉缩放系数，`DropletHoleClipper` 双点 `globalToLocal` 保证非 1.0 `uiScale` 下孔与胶囊重合。

</details>

## License

本库采用 **MIT License** 开源，详见 [LICENSE](LICENSE)。
