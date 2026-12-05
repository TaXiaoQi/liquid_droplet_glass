import 'package:flutter/material.dart';
import 'package:liquid_droplet_glass/liquid_droplet_glass.dart';

void main() => runApp(const Demo());

class Demo extends StatelessWidget {
  const Demo({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData(useMaterial3: true),
      darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
      home: const DemoPage(),
    );
  }
}

class DemoPage extends StatefulWidget {
  const DemoPage({super.key});

  @override
  State<DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<DemoPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tab =
      TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TabBarView(
          controller: _tab,
          children: const [
            _Page(label: '音乐'),
            _Page(label: '视频'),
            _Page(label: '直播'),
          ],
        ),
      ),
      // 底部悬浮水滴分段胶囊（顶部栏同理，放进自己的 Stack 即可）
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: DropletTabBarPill(controller: _tab, tabs: const [
          Tab(text: '音乐'),
          Tab(text: '视频'),
          Tab(text: '直播'),
        ]),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(label, style: Theme.of(context).textTheme.displayMedium),
    );
  }
}
