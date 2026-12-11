/// 按压/拖拽水滴动力学配方（底栏 _SlidingNavBottom 与顶栏
/// LiquidGlassTabIndicator 共用）：胀大/鼓出/边带折射/色散/形变弹簧的
/// 全部调优数值。均为用户逐项目测定稿（2026-11-26/27），改前先真机对照。
///
/// 数值出处：
/// - 按压横向胀大 ×(1+0.39p)、纵向鼓出 ×1.35、上限 1.39（LiquidIndicator
///   56dp→78dp bloom，用户定稿「水滴大小也恢复」）
/// - 速度胀大分量 0.22；边带折射 band 随按压 10→30dp（Xianyu 按压态
///   refractionHeight 接近水滴半径，「底栏弯曲」核心；固定 10dp 被否决）
/// - 折射 refract 14dp/56dp 基准、×1.25 基础强化（「折射大小调回去」
///   用户定稿），静息恒定全强度（随按压缩放被否决：静息水滴在内容丰富
///   背景上没有折射定义就糊成一团）
/// - 形变弹簧 620/22.9：速度归一 → 横向拉伸 0.40、纵向压扁补偿 0.54
library;

import 'dart:math' as math;

/// 按压横向胀大增益（k = 1 + press·gain）
const double kDropletPressGain = 0.39;

/// 纵向鼓出补偿倍率（按压时纵向 = 横向胀大 × bulge，鼓出栏缘）
const double kDropletBulge = 1.35;

/// 液态胀大上限（顶层水滴；LiquidIndicator 56dp→78dp bloom）
const double kDropletPressCap = 1.39;

/// 顶栏 pill 液态折射深度倍率：顶栏胶囊（48 行高）四周是白边距，原尺寸
/// 水滴鼓出 ~5px 够不到页面内容，镜缘环带弯折的全是白玻璃（用户实测
/// 「没有折射效果」）；底栏可见折射来自水滴鼓出栏体后压到的页面内容。
/// ×2 让顶栏液态折射深度（38.4×0.25×1.25×2 ≈ 24px）对齐底栏绝对弯折量
/// （66.5×0.25×1.25 ≈ 21px）——pill 行边缘线在镜缘环带里明显绕行
const double kTopDropletRefractBoost = 2.0;

/// 速度胀大分量增益（拖拽/飞行中 k = 1 + velocityMf·gain + press·gain）
const double kDropletVelocityGain = 0.22;

/// 边带折射 band 基准（dp）：静息下限
const double kDropletBandBaseDp = 56.0;
const double kDropletBandMinDp = 10.0;

/// 边带折射 band 按压增量（dp）：mf=1 时 band = 30dp ≈ 水滴半径
const double kDropletBandMaxDp = 20.0;

/// 折射 refract 基准（dp/56dp）与基础强化倍率（恒定全强度路径）
const double kDropletRefractDp = 14.0;
const double kDropletRefractBoost = 1.25;

/// 形变弹簧（横向拉伸/纵向压扁）：stiffness/damping
const double kDropletDeformStiffness = 620.0;
const double kDropletDeformDamping = 22.9;

/// 速度归一形变目标：横向拉伸 defX、纵向压扁补偿 compY（拉伸 0.40、
/// 纵向 0.40×0.54）
const double kDropletDeformX = 0.40;
const double kDropletDeformCompY = 0.54;

/// 按压逼近速率（指数逼近 ease-out 手感，底栏 Curves.easeOut 等效）
const double kDropletPressApproachRate = 14.0;

/// 速度→折射深度（mf）映射下限/区间：velPx > 45 才起、45→1450px/s 线性
/// 归一（松手/拖拽共用；拖拽贴地爬升的独立映射留在底栏本地）
const double kDropletVelocityMfFloor = 45.0;
const double kDropletVelocityMfRange = 1400.0;

/// 边带折射 band：随按压/速度 10→30dp（×edgeBoost）
double dropletBand(double dropH, double mf, {double edgeBoost = 1.0}) =>
    dropH *
    (kDropletBandMinDp + kDropletBandMaxDp * mf) /
    kDropletBandBaseDp *
    edgeBoost;

/// 折射基准量：dropletRefractBase(dropH) × mf（树内按压路径）或 ×
/// kDropletRefractBoost（顶层恒定全强度路径），两路径倍率语义不同，
/// 由调用方选择
double dropletRefractBase(double dropH, {double lensBoost = 1.0}) =>
    dropH * kDropletRefractDp / kDropletBandBaseDp * lensBoost;

/// 速度→折射深度 mf：velPx 超过下限后线性归一 0..1
double dropletVelocityMf(double velPx) => velPx > kDropletVelocityMfFloor
    ? ((velPx - kDropletVelocityMfFloor) / kDropletVelocityMfRange)
        .clamp(0.0, 1.0)
    : 0.0;

/// 按压量指数逼近（按下渐强/松手弹回，ease-out 手感）
double dropletApproachPress(double current, bool pressed, double dt) =>
    current +
    ((pressed ? 1.0 : 0.0) - current) *
        (1.0 - math.exp(-dt * kDropletPressApproachRate));

/// 形变弹簧（单轴）：横向拉伸与纵向压扁各一例，620/22.9 临档。
/// settled 阈值与底栏/顶栏原手写判定一致（v<0.001、x<0.002——肉眼
/// 不可见即视为落定）
class DropletDeformSpring {
  double x = 0;
  double v = 0;

  void step(double target, double dt) {
    v += ((target - x) * kDropletDeformStiffness - v * kDropletDeformDamping) *
        dt;
    x += v * dt;
  }

  void settle() {
    x = 0;
    v = 0;
  }

  bool get settled => v.abs() < 0.001 && x.abs() < 0.002;
}
