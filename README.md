# liquid_droplet_glass

自包含的 Flutter Liquid Glass 公开库（v0.2.9）：同一个内置 fragment shader（`shaders/liquid_glass.frag`，经 `flutter.shaders` 声明随包编译）驱动通用液态玻璃面板（`XianyuGlass` / `LiquidGlassPanel`）与水滴透镜（`LiquidGlassSurface(droplet: true)` / `LiquidDropletLens`）。

## v0.2.9 顶栏液态与分段水滴修复

- 面板去掉 `_solidOnly` 首烘验证门控：新 push 页面顶栏胶囊首帧即走实时液态折射，不再先渲染磨砂白兜底。
- `LiquidDropletTabIndicator` 静息态不再在 TabBar 内部嵌套绘制第二层 `shader BackdropFilter`（嵌套 backdrop 在部分设备退化为不透明灰饼盖住标签）；改为极轻通透玻璃底色 + Bilipai 胶囊高光 rim 叠加在真实标签上方，静息不裁孔让真实标签恒清晰；仅在按压/拖拽放大（`liquid`）时交顶层 `DropletOverlayHost` 透镜并开启孔裁剪让位捕获纹理。

## v0.2.9 水滴纵向中心锚定标签组中心

- 顶栏水滴快照 `rect` 纵向中心改为直接锚定真实 `TabBar` 内容捕获边界（`contentCaptureKey`）的屏幕视觉中心（与悬浮底栏 `anchorGroupCyLocal` 同源），横向宽度与左/右坐标仍经外层盒 `localToGlobal` 双点变换——消除内层 Stack 高度/内边距差异导致的静息水滴比标签中心偏上约 10 逻辑像素、压在下沿的问题；同时自动吸收宿主 `FittedBox` / `uiScale` 外观缩放。

## v0.2.9 捕获纹理原点修复

- 修复 `captureBoundarySync`：OffsetLayer.addToScene 自带父层 `layer.offset` 平移，原先只 scale 不抵消 offset，屏幕非 (0,0) 位置的边界抓出的纹理内容落在画布外成为全透明空图，导致水滴孔把标签裁掉却无法用 `compositeIcon` 重画（空泡盖字）。现先 `pushOffset(-layer.offset.dx, -layer.offset.dy)` 抵消，保证捕获图与原边界逐像素对齐。

## 顶栏分段水滴与悬浮底栏 1:1 对齐（v0.2.9）

- `LiquidDropletTabIndicator` 新增 `standaloneOverlay` 模式：每个指示器通过自身独立通道在根 `Overlay` 挂一个与悬浮底栏**完全相同的 `DropletOverlayHost`（`LiquidDropletLens` + `LiquidGlassSurface(droplet: true)` + `DropletEdgePainter`）**——静息/按压/拖拽连续几何、同一实时 `uImage` 折射面、同一 `compositeIcon` 图标/标签重着色（水滴移到哪哪染红、露出恢复基础灰）。
- 支持一页多个分段胶囊同时挂载：通道各自独立不互抢；页面被 push 覆盖或切后台（`TickerMode` 关闭、`ModalRoute.isCurrent=false`）自动隐藏，卸载清理无锁树/已 dispose 通知异常。
- 孔裁剪搭配同源 `PaintOnlyHoleClip` + `DropletHoleClipper(snapshot: channel.snapshot)`，对角点 `globalToLocal` 适配宿主 `FittedBox` / `uiScale` 外观缩放。

## 渲染架构（v0.2.9）

- **默认实时 `uImage` 背景采样**（对标 Bilipai `drawBackdrop`）：玻璃通过 `BackdropFilterLayer(ImageFilter.shader)` 在 GPU 合成期直接采样引擎实时背景纹理（`uSnapOn=0`），滚动/滑动由合成器逐帧连续更新，无需截屏、无定时器、无预截屏快照延迟。
- **滚动不冻结为静态缓存帧**：实时模式下 `_onOwnerScrollTick` 不再把面板切入低频 `chromeGlassFrame` 静态帧裁剪，竖向上下滚动不会一帧一帧跳。
- **水滴透镜与静息表面**：
  - 水滴折射走实时 `uImage` 玻璃面（`uPageOn=0` 统一走 `glassFace`），图标只由 `compositeIcon` 用采样器 1 的 `uIconTex` 1:1 合成一次——不重叠、不挖空泡。
  - 水滴在宿主 chrome 快照可用时也不混用其烘过的旧文字帧。
  - `DropletEdgePainter` 对齐 Bilipai `drawLiquidSphereSurface`：径向高光 + 侧缘压暗 + 纵向高光/内影 + 一整圈连续 SweepGradient 胶囊描边（静息也绘制，环宽约为短边 5%），不再是分段月牙白弧。
  - 透镜内 `uDropletBand` / `uDropletRefract` 自动乘视觉缩放系数，兼容宿主外观 `uiScale` / FittedBox 缩放（默认 0.9 档、大 1.035 档、特大 1.17 档）。
- **尺寸与外观缩放兼容**：`DropletHoleClipper` 对矩形左上、右下两点分别做 `globalToLocal` 换算（不是只转中心不转宽高），保证 `uiScale != 1` 时裁剪孔与水滴胶囊严格重合；折射参数随视觉缩放比例换算。

## 公开组件

| API | 说明 |
| --- | --- |
| `XianyuGlass`（别名 `LiquidGlassPanel`） | 通用液态玻璃面板/胶囊/卡片：squircle 裁剪、边带折射、色散、高光、背景模糊及内嵌 `GlassDropletLens`。 |
| `LiquidGlassSurface` | 水滴/mini 条/悬浮玻璃基元；`droplet: true` 驱动水滴透镜分支。 |
| `LiquidDropletLens` | 按压/静息水滴透镜组合件（`LiquidGlassSurface(droplet: true)` + `DropletEdgePainter`），支持 `depthEffect`/`edgeAmount`/`specular`/`dropletChroma` 透传。 |
| `DropletHoleClipper` / `PaintOnlyHoleClip` | 水滴孔路径裁剪（仅裁绘制不裁命中），两端 `globalToLocal` 换算以兼容宿主 FittedBox/UI 缩放。 |
| `LiquidGlassHost` | 宿主桥接单例：注入宿主 `ValueNotifier`、转场帧 `GlassChromeFrameData` 与抓帧回调。 |
| `liquidGlassShell` / `squircleGlassPath` | 外柔光投影 + 前景 rim 精修壳与 squircle 路径。 |
