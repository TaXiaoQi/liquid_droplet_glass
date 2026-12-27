import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_droplet_glass/liquid_droplet_glass.dart';

void main() {
  test('shader 资产以中性命名声明在 pubspec 中且文件存在', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('shaders/liquid_glass.frag'));
    expect(pubspec, isNot(contains('xianyu_liquid.frag')));
    expect(liquidGlassShaderAssetKey,
        'packages/liquid_droplet_glass/shaders/liquid_glass.frag');
    expect(File('shaders/liquid_glass.frag').existsSync(), isTrue);
    expect(liquidGlassOverrideProgramFuture, isNull);
  });

  test('sigma<=0.05 或 skipBlur/solidOnly 不生成模糊层判定', () {
    expect(
      RenderLiquidGlass.shouldPaintBlurLayer(
          blurSigma: 0, skipBlur: false, solidOnly: false),
      isFalse,
    );
    expect(
      RenderLiquidGlass.shouldPaintBlurLayer(
          blurSigma: 0.05, skipBlur: false, solidOnly: false),
      isFalse,
    );
    expect(
      RenderLiquidGlass.shouldPaintBlurLayer(
          blurSigma: 8, skipBlur: true, solidOnly: false),
      isFalse,
    );
    expect(
      RenderLiquidGlass.shouldPaintBlurLayer(
          blurSigma: 8, skipBlur: false, solidOnly: true),
      isFalse,
    );
    expect(
      RenderLiquidGlass.shouldPaintBlurLayer(
          blurSigma: 8, skipBlur: false, solidOnly: false),
      isTrue,
    );
  });

  test('override 程序 Future 被 loadLiquidGlassProgram 优先复用且可编译', () async {
    final compiled = ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');
    liquidGlassOverrideProgramFuture = compiled;
    try {
      final loaded = await loadLiquidGlassProgram();
      expect(identical(loaded, await compiled), isTrue);
    } finally {
      liquidGlassOverrideProgramFuture = null;
    }
  });

  testWidgets('LiquidGlassPanel 多帧挂载、参数更新与子组件渲染无异常', (tester) async {
    Widget host(double sigma, {bool solid = false, double radius = 20}) {
      return MaterialApp(
        home: Center(
          child: SizedBox(
            width: 220,
            height: 88,
            child: LiquidGlassPanel(
              radius: radius,
              blurSigma: sigma,
              solidOnly: solid,
              backgroundColor: const Color(0x22FFFFFF),
              child: const Text('liquid panel'),
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(host(0));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 32));
    }
    expect(find.text('liquid panel'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(host(6, solid: true, radius: 44));
    await tester.pump(const Duration(milliseconds: 64));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 120,
          height: 60,
          child: LiquidGlassRenderBox(blurSigma: 0),
        ),
      ),
    );
    await tester.pump();
    final renderObject = tester
        .renderObject<RenderLiquidGlass>(find.byType(LiquidGlassRenderBox));
    expect(renderObject.debugPaintedBlurLayer, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('水滴 LiquidGlassSurface 原参数兼容挂载与快照更新', (tester) async {
    Widget host({ui.Image? image}) => MaterialApp(
          home: Center(
            child: SizedBox(
              width: 160,
              height: 64,
              child: LiquidGlassSurface(
                radius: 32,
                refract: 8,
                chroma: 0.3,
                blurSigma: 0,
                backgroundColor: const Color(0x18FFFFFF),
                specular: 0.2,
                edgeAmount: 12,
                saturation: 1.0,
                droplet: true,
                dropletDepth: 0.4,
                dropletBand: 8,
                dropletRefract: 10,
                dropletChroma: 0.4,
                snapshotImage: image,
                snapshotExtentPx: const Size(160, 64),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
    await tester.pumpWidget(host());
    await tester.pump(const Duration(milliseconds: 64));
    expect(find.byType(LiquidGlassSurface), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(host());
    await tester.pump(const Duration(milliseconds: 64));
    expect(tester.takeException(), isNull);
  });

  testWidgets('GlassDropletLens 值相等性与 squircle/rim API 可用', (tester) async {
    const a = GlassDropletLens(
        center: Offset(10, 20),
        radius: 16,
        depth: 0.5,
        band: 8,
        refract: 6,
        chroma: 0.2);
    const b = GlassDropletLens(
        center: Offset(10, 20),
        radius: 16,
        depth: 0.5,
        band: 8,
        refract: 6,
        chroma: 0.2);
    expect(a, equals(b));
    final path =
        liquidGlassSquirclePath(const Rect.fromLTWH(0, 0, 100, 40), 20);
    expect(path.getBounds().width, 100);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => liquidGlassShell(
          context,
          child: const SizedBox(width: 20, height: 20),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
  });
}
