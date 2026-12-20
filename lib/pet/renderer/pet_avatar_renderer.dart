import 'package:flutter/widgets.dart';

import '../../mascot/mascot_assets.dart';
import '../director/pet_facts.dart';
import '../director/pet_performance.dart';

/// 导演层交给渲染层的只读语义快照（与底层采用 WebP 还是 Live2D 无关）。
class PetAvatarState {
  const PetAvatarState({
    required this.expression,
    required this.motion,
    required this.motionRevision,
    required this.scale,
    this.lookTarget = Offset.zero,
    this.isSpeaking = false,
    this.fallbackPose = MascotPose.stand,
    this.useFallbackPoseDirectly = false,
    this.animationsEnabled = true,
    this.floatingEnabled = true,
  });

  final PetExpression expression;
  final PetMotion motion;

  /// 每次触发新动作或推进新节拍时自增，便于渲染器重播一次性动作。
  final int motionRevision;
  final double scale;

  /// 预留：归一化视线坐标（-1.0 ~ 1.0），供未来 Live2D 眼球与头部追踪使用。
  final Offset lookTarget;

  /// 预留：当前是否在说话，供未来 Live2D 口型同步使用。
  final bool isSpeaking;

  /// 用户手选的静态默认姿态（纯待机无覆盖层时精确回显）。
  final MascotPose fallbackPose;
  final bool useFallbackPoseDirectly;

  /// 是否启用呼吸与微动效（与系统「减少动态效果」共同生效）。
  final bool animationsEnabled;

  /// 是否启用持续上下浮动（关闭后仅停止待机浮动，保留一次性交互微动效）。
  final bool floatingEnabled;
}

/// 可插拔桌宠渲染后端抽象接口。
///
/// 当前默认实现为 [SpriteAvatarRenderer]（静态多姿态 WebP + Flutter 微动效）；
/// 未来接入 Live2D 时，只需实现新的 `Live2DAvatarRenderer` 并替换注入即可。
abstract class PetAvatarRenderer {
  const PetAvatarRenderer();

  Widget build(BuildContext context, PetAvatarState state);

  /// 将窗口局部点击坐标映射为语义触碰部位（头 / 脸 / 身体）。
  PetHitZone hitTest(Offset localPosition, Size boxSize);
}
