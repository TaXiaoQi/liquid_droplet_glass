import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_droplet_glass/liquid_droplet_glass.dart';

void main() {
  testWidgets('DropletTabBarPill simple mode mounts and unmounts cleanly',
      (tester) async {
    final tab = TabController(length: 3, vsync: const TestVSync());
    addTearDown(tab.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: Padding(
            padding: const EdgeInsets.all(16),
            child: DropletTabBarPill(
              controller: tab,
              tabs: const [
                Tab(text: '单曲'),
                Tab(text: '歌单'),
                Tab(text: '专辑'),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(DropletTabBarPill), findsOneWidget);
    expect(find.text('歌单'), findsOneWidget);

    // 常规卸载（先卸载组件树，再释放外部 controller）不应抛异常。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('DropletTabBarPill unmount tolerates pre-disposed TabController',
      (tester) async {
    final tab = TabController(length: 3, vsync: const TestVSync());

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DropletTabBarPill(
            controller: tab,
            tabs: const [Tab(text: 'A'), Tab(text: 'B'), Tab(text: 'C')],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // 即使宿主误在子树卸载前释放 controller，dispose 也不空指针崩溃。
    tab.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
