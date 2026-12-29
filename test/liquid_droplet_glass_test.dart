import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_droplet_glass/liquid_droplet_glass.dart';

void main() {
  testWidgets('XianyuGlass mounts and renders child via unified library', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Center(
        child: SizedBox(
          width: 200,
          height: 64,
          child: XianyuGlass(
            radius: 20,
            refract: 10,
            chroma: 0.2,
            blurSigma: 2,
            backgroundColor: Color(0x22000000),
            specular: 0.2,
            edgeAmount: 10,
            child: Text('glass'),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('glass'), findsOneWidget);
    expect(find.byType(XianyuGlass), findsOneWidget);
  });

  testWidgets('LiquidGlassSurface mounts droplet mode', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Center(
        child: SizedBox(
          width: 90,
          height: 60,
          child: LiquidGlassSurface(
            radius: 30,
            refract: 0,
            chroma: 0,
            blurSigma: 0,
            backgroundColor: Color(0x22FFFFFF),
            specular: 0.12,
            edgeAmount: 0,
            saturation: 1.0,
            droplet: true,
            child: SizedBox.expand(),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(LiquidGlassSurface), findsOneWidget);
  });

  testWidgets('DropletHoleClipper subtracts active capsule hole from content box', (tester) async {
    final contentKey = GlobalKey();
    final barKey = GlobalKey();
    final boxSize = const Size(300, 64);
    bottomBarDropletChannel.snapshot.value = DropletOverlaySnapshot(
      rect: const Rect.fromLTWH(110, 10, 80, 44),
      shear: 0,
      liquid: true,
      radius: 22,
      refract: 10,
      band: 10,
      chroma: 0.5,
      depth: 0,
      press: 0,
      isDark: false,
      barTop: 0,
      barHeight: 64,
    );
    addTearDown(() => bottomBarDropletChannel.snapshot.value = null);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          key: barKey,
          width: 300,
          height: 64,
          child: Center(
            child: SizedBox(key: contentKey, width: 300, height: 64),
          ),
        ),
      ),
    );
    final clipper = DropletHoleClipper(contentKey: contentKey, barKey: barKey, active: true);
    final Path holed = clipper.getClip(boxSize);
    expect(holed.getBounds().width, closeTo(boxSize.width, 1));

    final activeOff = DropletHoleClipper(contentKey: contentKey, barKey: barKey, active: false);
    final Path plain = activeOff.getClip(boxSize);
    expect(plain.computeMetrics().length, greaterThan(0));
    expect(holed.computeMetrics().length, greaterThan(plain.computeMetrics().length - 1));
  });

  testWidgets('standaloneOverlay pills isolate droplet channels and clean up on unmount', (tester) async {
    final c1 = TabController(length: 2, vsync: const TestVSync());
    final c2 = TabController(length: 3, vsync: const TestVSync());
    final ch1 = DropletOverlayChannel();
    final ch2 = DropletOverlayChannel();
    final key1 = GlobalKey();
    final key2 = GlobalKey();

    Widget pill(TabController ctrl, DropletOverlayChannel ch, GlobalKey gk, List<Widget> tabs) {
      return SizedBox(
        height: 48,
        child: Stack(
          children: [
            Positioned.fill(child: RepaintBoundary(key: gk, child: TabBar(controller: ctrl, tabs: tabs))),
            Positioned.fill(
              child: LiquidDropletTabIndicator(
                controller: ctrl,
                barHeight: 48,
                channel: ch,
                contentCaptureKey: gk,
                standaloneOverlay: true,
              ),
            ),
          ],
        ),
      );
    }

    await tester.pumpWidget(MaterialApp(
      home: Column(
        children: [
          pill(c1, ch1, key1, const [Tab(text: 'A'), Tab(text: 'B')]),
          const SizedBox(height: 12),
          pill(c2, ch2, key2, const [Tab(text: 'X'), Tab(text: 'Y'), Tab(text: 'Z')]),
        ],
      ),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 32));
    }
    expect(tester.takeException(), isNull);
    expect(topStandaloneDropletChannels.channels, containsAll(<DropletOverlayChannel>[ch1, ch2]));
    final s1 = ch1.snapshot.value;
    final s2 = ch2.snapshot.value;
    expect(s1, isNotNull);
    expect(s2, isNotNull);
    // 两条独立通道、两个互不相同的胶囊几何（上下两个不同位置/宽度）
    expect(s1!.rect, isNot(equals(s2!.rect)));
    expect(s1.barHeight, closeTo(s2.barHeight, 0.5));

    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(tester.takeException(), isNull);
    expect(ch1.snapshot.value, isNull);
    expect(ch2.snapshot.value, isNull);
    expect(topStandaloneDropletChannels.channels, isEmpty);
    ch1.dispose();
    ch2.dispose();
    c1.dispose();
    c2.dispose();
  });
}
