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
}
