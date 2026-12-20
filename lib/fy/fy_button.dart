import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'fy_colors.dart';
import 'fy_marks.dart';
import 'fy_tokens.dart';
import 'fy_type.dart';

enum FyButtonKind { primary, ghost, danger }

/// 按钮。切角表示可点，按下时填充从左侧擦入，不用涟漪。
///
/// - [FyButtonKind.primary]：强调色填充，页面里唯一的主要操作。
/// - [FyButtonKind.ghost]：透明底 + 细线框，次要操作。
/// - [FyButtonKind.danger]：危险浅底 + 红字红框，删除、退出。
///
/// [busy] 为真时铺斜线纹并停止响应，不放转圈。
class FyButton extends StatefulWidget {
  const FyButton(
    this.label, {
    super.key,
    this.kind = FyButtonKind.primary,
    this.onPressed,
    this.icon,
    this.large = false,
    this.expand = false,
    this.busy = false,
  });

  final String label;
  final FyButtonKind kind;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// 登录页主按钮那种 54 高、16 号的尺寸。
  final bool large;
  final bool expand;
  final bool busy;

  @override
  State<FyButton> createState() => _FyButtonState();
}

class _FyButtonState extends State<FyButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wipe = AnimationController(vsync: this);
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  bool get _enabled => widget.onPressed != null && !widget.busy;
  bool get _active => _enabled && (_pressed || _hovered);

  void _animate() {
    // 按下 100ms 快速擦入；松开、悬停进出都是 280ms
    final duration = Fy.d(
      context,
      _active ? (_pressed ? Fy.press : Fy.wipe) : Fy.wipe,
    );
    if (duration == Duration.zero) {
      _wipe.value = _active ? 1 : 0;
      return;
    }
    _wipe.animateTo(_active ? 1 : 0, duration: duration, curve: Fy.mech);
  }

  @override
  void didUpdateWidget(covariant FyButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 按钮在点击后进入 busy/禁用时，InkWell 可能不再派发鼠标松开/移出回调；
    // 必须在禁用瞬间清掉按下/悬停标志，否则异步操作结束后会永久保持高亮反色。
    if (!_enabled && (_pressed || _hovered)) {
      _pressed = false;
      _hovered = false;
      _animate();
    }
  }

  @override
  void dispose() {
    _wipe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final enabled = _enabled;
    final primary = widget.kind == FyButtonKind.primary;
    final ghost = widget.kind == FyButtonKind.ghost;
    final danger = widget.kind == FyButtonKind.danger;

    final restFill = primary
        ? c.accent
        : ghost
        ? Colors.transparent
        : c.dangerFill;
    final restInk = primary
        ? c.onAccent
        : ghost
        ? c.ink2
        : c.danger;
    final activeFill = primary
        ? c.ink
        : ghost
        ? c.ink.withValues(alpha: 0.1)
        : c.danger;
    final activeInk = primary
        ? c.paper
        : ghost
        ? c.ink
        : c.onAccent;

    // 描边画在裁切边上，宽度取 2，被裁掉外侧一半后是 1px 内描边
    final BorderSide side;
    if (ghost) {
      side = BorderSide(color: c.rule, width: 2);
    } else if (danger) {
      side = BorderSide(color: c.danger, width: 2);
    } else {
      side = BorderSide.none;
    }
    final focusSide = _focused
        ? BorderSide(
            color: primary
                ? c.onAccent
                : ghost
                ? c.accentInk
                : c.danger,
            width: 4,
          )
        : side;

    final size = widget.large ? 16.0 : 14.0;
    final padding = EdgeInsets.symmetric(horizontal: widget.large ? 26 : 22);

    Widget face(Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, size: 20, color: color),
          const SizedBox(width: 10),
        ],
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FyType.label(color, size: size),
          ),
        ),
      ],
    );

    Widget body = ClipPath(
      clipper: const ShapeBorderClipper(shape: FyCutBorder.click()),
      child: SizedBox(
        height: widget.large ? 54 : Fy.touch,
        width: widget.expand ? double.infinity : null,
        child: AnimatedBuilder(
          animation: _wipe,
          builder: (context, _) {
            final t = _wipe.value.clamp(0.0, 1.0);
            return Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: restFill)),
                Positioned.fill(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: t,
                    heightFactor: 1,
                    child: ColoredBox(color: activeFill),
                  ),
                ),
                Padding(
                  padding: padding,
                  child: Center(
                    widthFactor: widget.expand ? null : 1,
                    child: face(restInk),
                  ),
                ),
                // 被擦到的部分文字反色：同一份文字按擦入宽度裁切后叠在上面。
                // 静止（t==0）时不构建这份文字：树里只有一份按钮文案
                if (t > 0)
                  Positioned.fill(
                    child: ClipRect(
                      clipper: FyFractionClipper(t),
                      child: ExcludeSemantics(
                        child: Padding(
                          padding: padding,
                          child: Center(
                            widthFactor: widget.expand ? null : 1,
                            child: face(activeInk),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        shape: FyCutBorder.click(side: focusSide),
                      ),
                    ),
                  ),
                ),
                if (widget.busy)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: FyHatch(
                        color: primary ? c.onAccent : c.accentInk,
                        alpha: 0.3,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: widget.onPressed == null ? 0.4 : 1,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: enabled ? widget.onPressed : null,
            onHighlightChanged: (value) {
              // 禁用后仍可能收到一次 false（松开/取消），必须处理以释放状态。
              if (value && !_enabled) return;
              if (value) HapticFeedback.selectionClick();
              setState(() => _pressed = value);
              _animate();
            },
            onHover: (value) {
              if (value && !_enabled) return;
              setState(() => _hovered = value);
              _animate();
            },
            onFocusChange: (value) => setState(() => _focused = value),
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            hoverColor: Colors.transparent,
            mouseCursor: SystemMouseCursors.click,
            child: body,
          ),
        ),
      ),
    );
  }
}

/// 图标按钮：44×44 的触控区，按下时底色变灰，没有外框。
class FyIconButton extends StatefulWidget {
  const FyIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.label,
    this.size = 22,
    this.trailing,
  });

  final IconData icon;
  final VoidCallback? onTap;

  /// 读屏用的名称。
  final String? label;
  final double size;

  /// 图标右侧的附加内容（主题按钮的 DARK / LIGHT 小字）。
  final Widget? trailing;

  @override
  State<FyIconButton> createState() => _FyIconButtonState();
}

class _FyIconButtonState extends State<FyIconButton> {
  bool _active = false;

  bool get _enabled => widget.onTap != null;

  @override
  void didUpdateWidget(covariant FyIconButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled && _active) _active = false;
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final icon = Icon(
      widget.icon,
      size: widget.size,
      color: _active ? c.ink : c.ink2,
    );
    return Semantics(
      button: true,
      label: widget.label,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          onHighlightChanged: (v) {
            if (v && !_enabled) return;
            setState(() => _active = v);
          },
          onHover: (v) {
            if (v && !_enabled) return;
            setState(() => _active = v);
          },
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
          child: AnimatedContainer(
            duration: Fy.d(context, Fy.press),
            height: Fy.touch,
            padding: widget.trailing == null
                ? EdgeInsets.symmetric(horizontal: (Fy.touch - widget.size) / 2)
                : const EdgeInsets.only(left: 8, right: 10),
            color: _active ? c.ink.withValues(alpha: 0.08) : Colors.transparent,
            child: widget.trailing == null
                ? Center(child: icon)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      icon,
                      const SizedBox(width: 6),
                      widget.trailing!,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
