import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;

/// 应用根部的截图边界：主题切换时先拍旧界面，新主题在下面生效，
/// 旧界面截图盖在上面并挖一个从点击位置扩大的圆孔，露出新主题。
/// 把这个 key 挂在 MaterialApp builder 最外层的 [RepaintBoundary] 上。
final GlobalKey appRepaintBoundaryKey = GlobalKey();

/// 以 [center]（屏幕坐标）为圆心做主题切换的圆圈扩散。
/// [change] 里执行真正的主题切换；系统开启减少动画时直接切换。
///
/// 时序（覆盖层必须先插再切，切换会整树重建，事后取 Overlay 不可靠）：
/// 截旧界面 → 插覆盖层（此刻全屏盖住旧界面）→ 在覆盖层内部执行 [change]
/// → 圆孔从点击位置扩大 → 播完自摘。
Future<void> fyRevealTheme(
  BuildContext context,
  Offset center,
  Future<void> Function() change,
) async {
  try {
    await _revealWithShot(context, center, change);
  } catch (_) {
    // 动画链路任何环节出错都不能吞掉切换本身：直接生效
    await change();
  }
}

/// 实际执行截图 + 覆盖层扩散；失败时抛给 [fyRevealTheme] 兜底。
Future<void> _revealWithShot(
  BuildContext context,
  Offset center,
  Future<void> Function() change,
) async {
  final still = MediaQuery.disableAnimationsOf(context);

  // 切换只生效一次：覆盖层、看门狗、兜底分支谁先跑到都行
  var applied = false;
  Future<void> applyOnce() async {
    if (applied) return;
    applied = true;
    await change();
  }

  // Web 上截图环节不可靠（toImage 回调不保证触发，会卡住切换）：
  // 直接瞬时切换，扩散动画只在原生平台使用。
  if (kIsWeb || still) {
    await applyOnce();
    return;
  }

  // 1. 拍下旧界面。toImage 极少情况下不返回（引擎侧卡住）：150ms 超时兜底，
  //    宁可放弃动画也不能卡住切换。
  final boundary =
      appRepaintBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
  ui.Image? shot;
  if (!still && boundary != null && boundary.hasSize) {
    try {
      shot = await boundary
          .toImage(pixelRatio: MediaQuery.devicePixelRatioOf(context))
          .timeout(
            const Duration(milliseconds: 150),
            onTimeout: () => throw Exception('capture timeout'),
          );
    } catch (_) {
      // 截图失败就退化为直接切换
    }
  }
  if (shot == null || !context.mounted) {
    shot?.dispose();
    await applyOnce();
    return;
  }

  // 2. 先插覆盖层（全屏盖住旧界面），由它负责执行 change 并动画揭晓
  final overlay = Overlay.of(context, rootOverlay: true);
  var finished = false;
  void finish() {
    if (finished) return;
    finished = true;
    entry.remove();
  }

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => _RevealLayer(
      image: shot!,
      center: center,
      change: applyOnce,
      onDone: finish,
    ),
  );
  overlay.insert(entry);

  // 看门狗：覆盖层若没在 400ms 内把切换跑起来（post-frame 未触发、层卡住），
  // 直接生效；1.5s 后仍未收场就强制摘层——任何情况下都不能让点击看起来没反应，
  // 也不能把旧界面截图盖死在屏幕上
  Timer(const Duration(milliseconds: 400), () {
    if (!applied) unawaited(applyOnce());
  });
  Timer(const Duration(milliseconds: 1500), () {
    if (!finished) finish();
  });
}

class _RevealLayer extends StatefulWidget {
  const _RevealLayer({
    required this.image,
    required this.center,
    required this.change,
    required this.onDone,
  });

  final ui.Image image;
  final Offset center;
  final Future<void> Function() change;
  final VoidCallback onDone;

  @override
  State<_RevealLayer> createState() => _RevealLayerState();
}

class _RevealLayerState extends State<_RevealLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  @override
  void initState() {
    super.initState();
    // change 与动画都要等依赖可用后再启动（initState 里不能读 InheritedWidget）
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    if (!mounted) {
      widget.image.dispose();
      widget.onDone();
      return;
    }
    final still = MediaQuery.disableAnimationsOf(context);
    try {
      await widget.change();
    } catch (_) {
      // 切换失败也要摘掉覆盖层，不能把屏幕盖死
    }
    if (!mounted) {
      widget.image.dispose();
      widget.onDone();
      return;
    }
    if (still) {
      widget.onDone();
      return;
    }
    _controller.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    widget.image.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_controller.value);
          return ClipPath(
            clipper: _HoleClipper(center: widget.center, t: t),
            child: RawImage(
              image: widget.image,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
            ),
          );
        },
      ),
    );
  }
}

/// 全屏矩形挖掉一个圆：圆从点击位置扩大，露出下面的新主题。
class _HoleClipper extends CustomClipper<Path> {
  const _HoleClipper({required this.center, required this.t});

  final Offset center;
  final double t;

  @override
  Path getClip(Size size) {
    final full = Path()..addRect(Offset.zero & size);
    // 半径取到最远角的距离，保证圆足够大时整屏都被挖空
    double d(Offset p) => (p - center).distance;
    final maxR = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ].map(d).reduce((a, b) => a > b ? a : b);
    final hole = Path()
      ..addOval(Rect.fromCircle(center: center, radius: maxR * t));
    return Path.combine(PathOperation.difference, full, hole);
  }

  @override
  bool shouldReclip(_HoleClipper old) => old.center != center || old.t != t;
}
