import 'package:flutter/material.dart';
import 'package:liquid_droplet_glass/liquid_droplet_glass.dart';

void main() => runApp(const GlassDemoApp());

class GlassDemoApp extends StatelessWidget {
  const GlassDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
          useMaterial3: true, colorSchemeSeed: const Color(0xFF3B7BFF)),
      darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
      home: const GlassDemoHome(),
    );
  }
}

class GlassDemoHome extends StatefulWidget {
  const GlassDemoHome({super.key});

  @override
  State<GlassDemoHome> createState() => _GlassDemoHomeState();
}

class _GlassDemoHomeState extends State<GlassDemoHome>
    with TickerProviderStateMixin {
  late final TabController _tab =
      TabController(length: 3, vsync: this, initialIndex: 1);
  int _page = 0;

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const _ColorfulWallpaper(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Liquid Glass 液态玻璃',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            shadows: [
                              Shadow(color: Colors.black26, blurRadius: 8)
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 340,
                        height: 56,
                        child: LiquidGlassSurface(
                          radius: 28,
                          refract: 18,
                          chroma: 0.4,
                          blurSigma: 8,
                          backgroundColor: const Color(0x33FFFFFF),
                          specular: 0.6,
                          edgeAmount: 14,
                          saturation: 1.3,
                          child: Row(
                            children: [
                              Expanded(
                                child: _ModeButton(
                                  label: '玻璃面板',
                                  selected: _page == 0,
                                  onTap: () => setState(() => _page = 0),
                                ),
                              ),
                              Expanded(
                                child: _ModeButton(
                                  label: '水滴透镜',
                                  selected: _page == 1,
                                  onTap: () => setState(() => _page = 1),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      child: _page == 0
                          ? const _PanelsPage()
                          : _DropletPage(tabController: _tab),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton(
      {required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: onTap,
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: selected
                ? Colors.white.withValues(alpha: 0.88)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected ? const Color(0xFF1B2A6B) : Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _ColorfulWallpaper extends StatelessWidget {
  const _ColorfulWallpaper();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF18276B), Color(0xFF34145E), Color(0xFF0C3450)],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: const [
          Positioned(
              left: -80,
              top: 80,
              child: _Orb(color: Color(0xFFFF5E7E), size: 460)),
          Positioned(
              right: -60,
              top: -60,
              child: _Orb(color: Color(0xFF38D9FF), size: 480)),
          Positioned(
              left: 360,
              bottom: -120,
              child: _Orb(color: Color(0xFFFFB340), size: 520)),
          Positioned(
              right: 80,
              bottom: -60,
              child: _Orb(color: Color(0xFF7C4DFF), size: 460)),
          Positioned.fill(child: CustomPaint(painter: _StripePainter())),
        ],
      ),
    );
  }
}

class _StripePainter extends CustomPainter {
  const _StripePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x24FFFFFF);
    final thin = Paint()
      ..color = const Color(0x30FFFFFF)
      ..strokeWidth = 2;
    for (double x = -size.height; x < size.width + size.height; x += 44) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 12, size.height), paint);
    }
    for (double y = 120; y < size.height; y += 110) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), thin);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Orb extends StatelessWidget {
  const _Orb({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color,
            color.withValues(alpha: 0.5),
            color.withValues(alpha: 0)
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
    );
  }
}

class _PanelsPage extends StatelessWidget {
  const _PanelsPage();

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('panels'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '同一个 fragment shader 驱动边带折射、色散、内高光与实时背景采样',
          style: TextStyle(color: Colors.white70, fontSize: 18),
        ),
        const SizedBox(height: 22),
        Expanded(
          flex: 5,
          child: Row(
            children: const [
              Expanded(
                child: _GlassDemoCard(
                  title: '柔和液态面板',
                  subtitle: 'refract 30 · chroma 0.6 · blur 6',
                  icon: Icons.auto_awesome_rounded,
                  refract: 30,
                  chroma: 0.6,
                  blurSigma: 6,
                  specular: 0.65,
                  edgeAmount: 22,
                  saturation: 1.45,
                  depthEffect: 0,
                ),
              ),
              SizedBox(width: 28),
              Expanded(
                child: _GlassDemoCard(
                  title: '强折射色散面板',
                  subtitle: 'refract 56 · chroma 1.8 · depth 0.35',
                  icon: Icons.blur_on_rounded,
                  refract: 56,
                  chroma: 1.8,
                  blurSigma: 3,
                  specular: 0.9,
                  edgeAmount: 30,
                  saturation: 1.6,
                  depthEffect: 0.35,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        Center(
          child: SizedBox(
            width: 680,
            height: 88,
            child: LiquidGlassPanel(
              radius: 44,
              refract: 24,
              chroma: 0.5,
              blurSigma: 8,
              backgroundColor: const Color(0x2EFFFFFF),
              specular: 0.75,
              edgeAmount: 18,
              saturation: 1.4,
              alwaysLive: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 30),
                child: Row(
                  children: const [
                    Icon(Icons.play_circle_fill_rounded,
                        color: Colors.white, size: 44),
                    SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '夜空中最亮的星',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w700),
                          ),
                          Text('逃跑计划 · 正在播放',
                              style: TextStyle(
                                  color: Colors.white70, fontSize: 14)),
                        ],
                      ),
                    ),
                    Icon(Icons.skip_next_rounded,
                        color: Colors.white, size: 32),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _GlassDemoCard extends StatelessWidget {
  const _GlassDemoCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.refract,
    required this.chroma,
    required this.blurSigma,
    required this.specular,
    required this.edgeAmount,
    required this.saturation,
    required this.depthEffect,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final double refract;
  final double chroma;
  final double blurSigma;
  final double specular;
  final double edgeAmount;
  final double saturation;
  final double depthEffect;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassPanel(
      radius: 34,
      refract: refract,
      chroma: chroma,
      blurSigma: blurSigma,
      backgroundColor: const Color(0x22FFFFFF),
      specular: specular,
      edgeAmount: edgeAmount,
      saturation: saturation,
      depthEffect: depthEffect,
      alwaysLive: true,
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, color: Colors.white, size: 34),
                const SizedBox(width: 12),
                Text(title,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w700)),
              ],
            ),
            Text(subtitle,
                style: const TextStyle(
                    color: Colors.white, fontSize: 17, height: 1.5)),
            const Text('液态玻璃卡片内容',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _DropletPage extends StatelessWidget {
  const _DropletPage({required this.tabController});

  final TabController tabController;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('droplet'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '同一管线：静息浅胶囊 → 按压凸透镜全表面放大 + 边带色散与 rim 高光',
          style: TextStyle(color: Colors.white70, fontSize: 18),
        ),
        const SizedBox(height: 22),
        SizedBox(
          height: 210,
          child: Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(48),
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFFFF6B8B),
                        Color(0xFFFFC357),
                        Color(0xFF5CE1E6),
                        Color(0xFF5B8CFF)
                      ],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Row(
                  children: const [
                    Expanded(child: _LensDemo(depth: 0, press: 0, scale: 1.0)),
                    Expanded(
                        child:
                            _LensDemo(depth: 0.55, press: 0.55, scale: 1.12)),
                    Expanded(
                        child: _LensDemo(depth: 1.0, press: 1.0, scale: 1.24)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Row(
          children: [
            Expanded(
                child: Center(
                    child: Text('静息 depth 0',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w600)))),
            Expanded(
                child: Center(
                    child: Text('按压 depth 0.55',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w600)))),
            Expanded(
                child: Center(
                    child: Text('放大 depth 1.0',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w600)))),
          ],
        ),
        const Spacer(),
        Center(
          child: SizedBox(
            width: 560,
            child: DropletTabBarPill(
              controller: tabController,
              accentColor: const Color(0xFFFF5252),
              tabs: const [
                Tab(text: '单曲'),
                Tab(text: '歌单'),
                Tab(text: '专辑'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _LensDemo extends StatelessWidget {
  const _LensDemo(
      {required this.depth, required this.press, required this.scale});

  final double depth;
  final double press;
  final double scale;

  @override
  Widget build(BuildContext context) {
    const w = 250.0;
    const h = 104.0;
    return Center(
      child: Transform.scale(
        scale: scale,
        child: SizedBox(
          width: w,
          height: h,
          child: LiquidDropletLens(
            radius: h / 2,
            press: press,
            depth: depth,
            band: w * (10 + 20 * depth) / 56,
            refract: w * 14 / 56 * 1.25,
            chroma: 0.8,
            isDark: false,
          ),
        ),
      ),
    );
  }
}
