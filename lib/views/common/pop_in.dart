import 'package:flutter/material.dart';

import '../../fy/fy_tokens.dart';

/// 机械干脆入场：微缩放 + 淡入（使用 [Fy.snap] 迅速到位，不做果冻回弹）。
/// 每次进入页面播放一次，并尊重系统「减少动态效果」。
class PopIn extends StatefulWidget {
  final Widget child;
  final double fromScale;
  final Duration duration;

  const PopIn({
    super.key,
    required this.child,
    this.fromScale = 0.92,
    this.duration = Fy.wipe,
  });

  @override
  State<PopIn> createState() => _PopInState();
}

class _PopInState extends State<PopIn> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  bool _started = false;

  late final Animation<double> _scale = Tween(
    begin: widget.fromScale,
    end: 1.0,
  ).animate(CurvedAnimation(parent: _controller, curve: Fy.snap));

  late final Animation<double> _opacity = Tween(begin: 0.0, end: 1.0).animate(
    CurvedAnimation(
      parent: _controller,
      curve: const Interval(0, 0.65, curve: Fy.ease),
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final duration = Fy.d(context, widget.duration);
    if (duration == Duration.zero) {
      _controller.value = 1.0;
      return;
    }
    _controller.duration = duration;
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: FadeTransition(opacity: _opacity, child: widget.child),
    );
  }
}
