# liquid_droplet_glass

iOS 26/27 · macOS 26 Liquid Glass 风格的**水滴指示器**效果库（Flutter）。

pub.dev 现有的液态玻璃包（`liquid_glass_widgets` / `flutter_liquid_glass` /
`glass_widget` 等）只提供玻璃容器、折射面板、morph 形变——**没有**水滴
指示器这一形态。本库补齐的就是这一块：

- 透镜全表面放大折射（凸透镜深度随按压/速度渐强）
- 边带折射（band 10→30dp 随按压，栏缘穿过水滴中部被大幅弯折）
- 7 谱色散 + 缘外溢月牙带（彩虹只画水滴超出栏缘的部分）
- 栏内容捕获纹理 1:1 原位合成（透镜内图标/文字恒清晰，永不糊）
- tint 按折射内容亮度动态反色（亮背景黑 10% / 暗背景白 10%，纯色白底
  上白水滴不再隐形）
- rim 高光描边（中央辉光 + 顶部透光 + 按压内阴影环）
- 拖拽跟手：位置弹簧 420/25.4、形变弹簧 620/22.9、拉伸 0.40 / 纵向补偿
  0.54；拖动换页直跟手指、松手吸附最近档并欠阻尼回弹；甩动取下一档

## 架构

```
shaders/xianyu_liquid.frag     # 唯一效果资产（uniform 槽 0-45）
lib/src/
├── droplet_live_surface.dart  # LiquidGlassSurface：双层 BackdropFilter
│                              # （blur + ImageFilter.shader）+ uniform 写入
│                              # + 能力降级链（shader 不支持/加载失败 → 磨砂）
├── droplet_lens.dart          # LiquidDropletLens：水滴透镜公共渲染入口
│                              # （depth=0 静息 / >0 按压放大，同一管线）
├── droplet_edge_painter.dart  # DropletEdgePainter：rim 高光描边
├── droplet_content_capture.dart # DropletContentCapture（几何稳定门+
│                              # 120ms 节流 toImage）/ DropletHoleClip
├── droplet_tab_indicator.dart # LiquidDropletTabIndicator（交互层）
│                              # + DropletTabBarPill（开箱组合件）
└── droplet_ambience.dart      # DropletAmbience：宿主滚动/拖拽/转场
                               # 信号注入点（空闲冻结+滚动唤醒的节流）
```

## 快速开始

```dart
// 开箱即用（TabController 驱动）
DropletTabBarPill(
  controller: _tabController,
  tabs: const [Tab(text: '音乐'), Tab(text: '视频'), Tab(text: '直播')],
)
```

自定义宿主（已有玻璃 pill / 底栏）：

```dart
Stack(
  children: [
    DropletHoleClip(
      rect: _dropletRect,
      child: RepaintBoundary(key: _contentKey, child: myTabBar),
    ),
    Positioned.fill(
      child: LiquidDropletTabIndicator(
        controller: _tabController,
        barHeight: 48,
        contentCaptureKey: _contentKey,
        dropletRectOut: _dropletRect,
      ),
    ),
  ],
)
```

裸渲染入口（自有管线项目）：

```dart
LiquidDropletLens(
  radius: 28, press: press, depth: mf,
  band: d * (10 + 20 * mf) / 56,
  refract: d * 14 / 56 * 1.25,
  chroma: 0.5, isDark: isDark,
  iconImage: capturedTexture?.image, ...
)
```

## 宿主接线（可选）

把 app 全局信号喂给 `DropletAmbience` 以启用空闲冻结/滚动唤醒节流：

```dart
myScrollController.addListener(() {
  DropletAmbience.scrollOffset.value = myScrollController.offset;
  DropletAmbience.scrollTick.value++;
});
```

不接也能跑，只是波动相位不刷新（几何/折射仍随宿主 rebuild 刷新）。

## 平台要求

- Flutter ≥ 3.24，引擎支持 `ImageFilter.shader`（Impeller；不支持的
  环境自动降级为磨砂 blur + tint）
- 纹理捕获用 `RenderRepaintBoundary.toImage`，无额外原生依赖
