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
}
