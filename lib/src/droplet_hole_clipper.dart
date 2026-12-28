import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'droplet_overlay.dart';

/// 水滴胶囊孔裁剪：液态期间真实 tabRow 在水滴胶囊内让位 shader 折射图标
///（胶囊内 shader 已用捕获纹理重画折射图标，实图标不裁会以原样叠在折射
/// 图上方成双影）；胶囊外照常显示。仅裁栏顶以下——overlay 折射层只含
/// 页面内容（不含栏子树），越过栏顶的 badge 若被裁会凭空消失。
///
/// 默认消费底栏水滴通道 [bottomBarDropletChannel]；顶栏 pill 可传入
/// [snapshot] = `topTabDropletChannel.snapshot` 复用同一裁剪。
class DropletHoleClipper extends CustomClipper<Path> {
  const DropletHoleClipper({
    required this.contentKey,
    required this.barKey,
    this.active = true,
    this.snapshot,
  });

  /// tabRow 的 RepaintBoundary 键（兼作坐标换算盒：Center 撑满 bar 盒）
  final GlobalKey contentKey;

  /// 底栏盒键（栏顶全局 y 换算）
  final GlobalKey barKey;

  /// false = 孔关闭（返回整面矩形，不裁任何像素）：液态恒开孔，真实图标
  /// 让位 1:1 捕获图标
  final bool active;

  /// 快照来源（默认底栏水滴通道）
  final ValueListenable<DropletOverlaySnapshot?>? snapshot;

  @override
  Path getClip(Size size) {
    final base = Path()..addRect(Offset.zero & size);
    if (!active) return base;
    final snap = (snapshot ?? bottomBarDropletChannel.snapshot).value;
    // 静息也裁：静息水滴同样由 overlay 用捕获纹理重画图标（与按压态
    // 同一管线），实图标不裁会在玻璃面内叠成双影
    if (snap == null) return base;
    final ro = contentKey.currentContext?.findRenderObject();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize) return base;
    // 快照几何为全局逻辑坐标（与通道写入同帧实测、含 paint 变换），
    // 换算到裁剪盒本地。胶囊孔与 overlay 的裁剪同形（横向半长 =
    // rect 宽/2、圆角 = rect 高/2），真实图标在整颗胶囊内让位折射图标
    final center = ro.globalToLocal(snap.rect.center);
    final capsuleRect = Rect.fromCenter(
      center: center,
      width: snap.rect.width,
      height: snap.rect.height,
    );
    final capsule = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          capsuleRect,
          Radius.circular(snap.rect.height / 2),
        ),
      );
    final barRo = barKey.currentContext?.findRenderObject();
    var barTopLocal = 0.0;
    if (barRo is RenderBox && barRo.attached && barRo.hasSize) {
      barTopLocal = ro.globalToLocal(Offset(0, snap.barTop)).dy;
    }
    // 孔 = 胶囊 ∩ 栏顶以下条带
    final strip = Path()
      ..addRect(
        Rect.fromLTRB(
          -size.width,
          barTopLocal,
          size.width * 2,
          size.height * 2,
        ),
      );
    final hole = Path.combine(PathOperation.intersect, capsule, strip);
    return Path.combine(PathOperation.difference, base, hole);
  }

  @override
  bool shouldReclip(DropletHoleClipper oldClipper) => true;
}
