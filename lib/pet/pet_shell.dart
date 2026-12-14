import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../core/window_service.dart';
import '../fy/fy.dart';
import '../mascot/mascot_assets.dart';
import '../mascot/mascot_config.dart';
import '../mascot/mascot_lines.dart';
import '../mascot/mascot_widget.dart';
import '../providers/config_provider.dart';

/// 桌宠窗口内容：角色 + 气泡 + 手势。
///
/// 交互约定：
/// - 单击：说一句话，4 秒收起
/// - 拖动：移动窗口，停止后保存位置
/// - 双击：点击穿透测试，8 秒后自动恢复
/// - 右键：菜单（姿态 / 台词 / 尺寸 / 穿透 / 主题 / 退出）
class PetShell extends StatefulWidget {
  const PetShell({super.key});

  @override
  State<PetShell> createState() => _PetShellState();
}

class _PetShellState extends State<PetShell> with WindowListener {
  String? _line;
  Timer? _lineTimer;
  Timer? _saveTimer;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    _lineTimer?.cancel();
    _saveTimer?.cancel();
    super.dispose();
  }

  /// 拖动过程中会持续触发，停止 500ms 后再落盘。
  @override
  void onWindowMove() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _savePosition);
  }

  Future<void> _savePosition() async {
    if (!mounted) return;
    final position = await windowManager.getPosition();
    if (!mounted) return;
    await context.read<ConfigProvider>().setPosition(position);
  }

  void _say(String text) {
    _lineTimer?.cancel();
    setState(() => _line = text);
    _lineTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _line = null);
    });
  }

  void _poke() {
    final line = MascotLines.randomTap(
      context.read<ConfigProvider>().tone,
      slot: MascotSlot.home,
    );
    if (line != null) _say(line);
  }

  /// 穿透开启后窗口不再接收鼠标事件，所以这里限时 8 秒自动恢复，
  /// 等阶段 3 有了全局热键再改成手动开关。
  Future<void> _testClickThrough() async {
    final config = context.read<ConfigProvider>();
    await config.setClickThrough(true);
    await WindowService.instance.applyClickThrough(true);
    _say('穿透测试：8 秒后恢复');
    await Future<void>.delayed(const Duration(seconds: 8));
    if (!mounted) return;
    await config.setClickThrough(false);
    await WindowService.instance.applyClickThrough(false);
  }

  List<PopupMenuEntry<String>> _menuItems(ConfigProvider config) {
    final colors = FyColors.of(context);

    PopupMenuItem<String> check(String value, String label, bool on) {
      return PopupMenuItem<String>(
        value: value,
        height: 36,
        child: Row(
          children: [
            SizedBox(
              width: 16,
              child: on
                  ? Icon(Icons.check, size: 14, color: colors.accentInk)
                  : null,
            ),
            Text(label, style: FyType.text(13, color: colors.ink)),
          ],
        ),
      );
    }

    PopupMenuItem<String> head(String label) => PopupMenuItem<String>(
      enabled: false,
      height: 26,
      child: Text(
        label,
        style: FyType.mono(9, color: colors.dim, spacing: 1),
      ),
    );

    return [
      head('// POSE'),
      for (final pose in MascotPose.values)
        check('pose:${pose.name}', _poseLabel(pose), config.pose == pose),
      const PopupMenuDivider(height: 8),
      head('// TONE'),
      for (final tone in MascotTone.values)
        check('tone:${tone.name}', tone.label, config.tone == tone),
      const PopupMenuDivider(height: 8),
      head('// SIZE'),
      check('scale:0.8', '小', config.scale == 0.8),
      check('scale:1.0', '中', config.scale == 1.0),
      check('scale:1.2', '大', config.scale == 1.2),
      const PopupMenuDivider(height: 8),
      PopupMenuItem<String>(
        value: 'through',
        height: 36,
        child: Text('点击穿透测试（8 秒）', style: FyType.text(13, color: colors.ink)),
      ),
      PopupMenuItem<String>(
        value: 'theme',
        height: 36,
        child: Text('切换主题', style: FyType.text(13, color: colors.ink)),
      ),
      PopupMenuItem<String>(
        value: 'quit',
        height: 36,
        child: Text('退出', style: FyType.text(13, color: colors.ink)),
      ),
    ];
  }

  String _poseLabel(MascotPose pose) => switch (pose) {
    MascotPose.stand => '站立',
    MascotPose.smile => '微笑',
    MascotPose.thumbsup => '点赞',
    MascotPose.salute => '敬礼',
    MascotPose.cool => '酷',
    MascotPose.lively => '活泼',
  };

  Future<void> _showMenu() async {
    final config = context.read<ConfigProvider>();
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        box.localToGlobal(Offset.zero, ancestor: overlay),
        box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );

    final value = await showMenu<String>(
      context: context,
      position: position,
      items: _menuItems(config),
    );
    if (!mounted || value == null) return;

    if (value.startsWith('pose:')) {
      final name = value.substring(5);
      await config.setPose(MascotPose.values.firstWhere((p) => p.name == name));
      return;
    }
    if (value.startsWith('tone:')) {
      final name = value.substring(5);
      await config.setTone(
        MascotTone.values.firstWhere((t) => t.name == name),
      );
      _poke();
      return;
    }
    if (value.startsWith('scale:')) {
      await config.setScale(double.parse(value.substring(6)));
      return;
    }

    switch (value) {
      case 'through':
        await _testClickThrough();
        break;
      case 'theme':
        final next = switch (config.themeMode) {
          ThemeMode.dark => ThemeMode.light,
          ThemeMode.light => ThemeMode.system,
          ThemeMode.system => ThemeMode.dark,
        };
        await config.setThemeMode(next);
        _say('主题：${next.name}');
        break;
      case 'quit':
        await _savePosition();
        await WindowService.instance.quit();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = context.watch<ConfigProvider>();
    final colors = FyColors.of(context);

    return Material(
      color: Colors.transparent,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _poke,
        onDoubleTap: _testClickThrough,
        onPanStart: (_) => windowManager.startDragging(),
        onSecondaryTap: _showMenu,
        child: Stack(
          children: [
            Align(
              alignment: Alignment.bottomCenter,
              child: IgnorePointer(
                child: _Breathe(
                  child: MascotWidget.pose(
                    config.pose,
                    slot: MascotSlot.home,
                    height: 240 * config.scale,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 6,
              right: 6,
              top: 6,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                child: _line == null
                    ? const SizedBox.shrink()
                    : Container(
                        key: ValueKey<String>(_line!),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: colors.panel,
                          border: Border.all(color: colors.rule),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '// PET',
                              style: FyType.mono(9, color: colors.dim, spacing: 1),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _line!,
                              style: FyType.text(
                                13,
                                color: colors.ink,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 待机呼吸：低频上下浮动 ±4px。
///
/// 系统开启「减少动态效果」时完全静止，避免桌宠变成干扰源。
class _Breathe extends StatefulWidget {
  const _Breathe({required this.child});

  final Widget child;

  @override
  State<_Breathe> createState() => _BreatheState();
}

class _BreatheState extends State<_Breathe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 0.5;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final dy = -4 * math.sin(_controller.value * math.pi);
        return Transform.translate(offset: Offset(0, dy), child: child);
      },
      child: widget.child,
    );
  }
}
