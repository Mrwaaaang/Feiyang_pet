import 'dart:async';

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
/// - 拖动：移动窗口
/// - 双击：点击穿透测试，8 秒后自动恢复
/// - 右键：菜单（穿透 / 主题 / 退出）
class PetShell extends StatefulWidget {
  const PetShell({super.key});

  @override
  State<PetShell> createState() => _PetShellState();
}

class _PetShellState extends State<PetShell> {
  String? _line;
  Timer? _lineTimer;

  @override
  void dispose() {
    _lineTimer?.cancel();
    super.dispose();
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

  Future<void> _showMenu() async {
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
      items: const [
        PopupMenuItem(value: 'through', child: Text('点击穿透测试（8 秒）')),
        PopupMenuItem(value: 'theme', child: Text('切换深浅主题')),
        PopupMenuItem(value: 'quit', child: Text('退出')),
      ],
    );
    if (!mounted || value == null) return;

    switch (value) {
      case 'through':
        await _testClickThrough();
        break;
      case 'theme':
        final config = context.read<ConfigProvider>();
        final next = switch (config.themeMode) {
          ThemeMode.dark => ThemeMode.light,
          ThemeMode.light => ThemeMode.system,
          ThemeMode.system => ThemeMode.dark,
        };
        await config.setThemeMode(next);
        _say('主题：${next.name}');
        break;
      case 'quit':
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
                child: MascotWidget.pose(
                  MascotPose.stand,
                  slot: MascotSlot.home,
                  height: 240 * config.scale,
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
