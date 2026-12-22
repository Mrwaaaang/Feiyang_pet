import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../mascot/mascot_assets.dart';
import '../../mascot/mascot_config.dart';
import '../../mascot/mascot_widget.dart';
import '../director/pet_facts.dart';
import '../director/pet_performance.dart';
import 'pet_avatar_renderer.dart';

/// 当前默认的 WebP 静态多姿态渲染器：将语义状态降维投影为 [MascotPose] 并叠加微动效。
class SpriteAvatarRenderer extends PetAvatarRenderer {
  const SpriteAvatarRenderer();

  /// 将语义化的 [PetAvatarState] 投影为最贴合的 WebP 静态姿态。
  static MascotPose resolvePose(PetAvatarState state) {
    if (state.useFallbackPoseDirectly) return state.fallbackPose;

    switch (state.motion) {
      case PetMotion.sipCoffee:
        return MascotPose.coffee;
      case PetMotion.thumbsUp:
        return MascotPose.thumbsup;
      case PetMotion.salute:
        return MascotPose.salute;
      case PetMotion.wave:
        return MascotPose.lively;
      case PetMotion.idle:
      case PetMotion.nod:
      case PetMotion.bounce:
      case PetMotion.shake:
        break;
    }

    return switch (state.expression) {
      PetExpression.angry => MascotPose.angry,
      PetExpression.shocked => MascotPose.shocked,
      PetExpression.cool => MascotPose.cool,
      PetExpression.wink => MascotPose.wink,
      PetExpression.happy => MascotPose.smile,
      PetExpression.sleepy => MascotPose.coffee,
      PetExpression.neutral => MascotPose.stand,
    };
  }

  @override
  Widget build(BuildContext context, PetAvatarState state) {
    return _SpriteAvatarView(state: state);
  }

  /// 静态图阶段按角色区域纵向比例粗略估算触碰部位。
  @override
  PetHitZone hitTest(Offset localPosition, Size boxSize) {
    if (boxSize.height <= 0) return PetHitZone.unknown;
    // 角色靠底对齐，高度约占窗口的 75%；换算到角色自身 0..1 纵向坐标。
    final avatarTop = (boxSize.height - 240).clamp(0.0, boxSize.height * 0.35);
    final relY =
        (localPosition.dy - avatarTop) /
        math.max(1.0, boxSize.height - avatarTop);
    if (relY < 0.0 || relY > 1.05) return PetHitZone.unknown;
    if (relY < 0.28) return PetHitZone.head;
    if (relY < 0.52) return PetHitZone.face;
    return PetHitZone.body;
  }
}

class _SpriteAvatarView extends StatefulWidget {
  const _SpriteAvatarView({required this.state});

  final PetAvatarState state;

  @override
  State<_SpriteAvatarView> createState() => _SpriteAvatarViewState();
}

class _SpriteAvatarViewState extends State<_SpriteAvatarView>
    with TickerProviderStateMixin {
  late final AnimationController _breatheController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  late final AnimationController _motionController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  PetMotion _playingMotion = PetMotion.idle;

  bool get _disableAnimations =>
      !widget.state.animationsEnabled ||
      MediaQuery.disableAnimationsOf(context);

  bool get _enableFloating =>
      !_disableAnimations && widget.state.floatingEnabled;

  void _syncAnimationMode() {
    if (_disableAnimations) {
      _breatheController.stop();
      _breatheController.value = 0.0;
      _motionController.stop();
      _motionController.value = 0.0;
      return;
    }
    if (!_enableFloating) {
      _breatheController.stop();
      _breatheController.value = 0.0;
    } else if (!_breatheController.isAnimating) {
      _breatheController.repeat(reverse: true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimationMode();
  }

  @override
  void didUpdateWidget(covariant _SpriteAvatarView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimationMode();
    if (widget.state.motionRevision != oldWidget.state.motionRevision &&
        !_disableAnimations) {
      _triggerMotion(widget.state.motion);
    }
  }

  void _triggerMotion(PetMotion motion) {
    if (motion == PetMotion.bounce ||
        motion == PetMotion.shake ||
        motion == PetMotion.nod) {
      _playingMotion = motion;
      _motionController.forward(from: 0.0);
    }
  }

  Offset _motionOffset() {
    if (!_motionController.isAnimating) return Offset.zero;
    final t = _motionController.value;
    return switch (_playingMotion) {
      PetMotion.bounce => Offset(0, -10 * math.sin(t * math.pi)),
      PetMotion.nod => Offset(0, 6 * math.sin(t * math.pi)),
      PetMotion.shake => Offset(6 * math.sin(t * math.pi * 4) * (1 - t), 0),
      _ => Offset.zero,
    };
  }

  @override
  void dispose() {
    _breatheController.dispose();
    _motionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pose = SpriteAvatarRenderer.resolvePose(widget.state);
    return AnimatedBuilder(
      animation: Listenable.merge([_breatheController, _motionController]),
      builder: (context, child) {
        final breatheDy = -4 * math.sin(_breatheController.value * math.pi);
        final impulse = _motionOffset();
        return Transform.translate(
          offset: Offset(impulse.dx, breatheDy + impulse.dy),
          child: child,
        );
      },
      child: MascotWidget.pose(
        pose,
        slot: MascotSlot.home,
        height: 240 * widget.state.scale,
        floating: false,
      ),
    );
  }
}
