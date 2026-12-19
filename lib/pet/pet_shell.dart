import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../core/autostart_service.dart';
import '../core/fullscreen_watcher.dart';
import '../core/hotkey_service.dart';
import '../core/tray_service.dart';
import '../core/window_service.dart';
import '../fy/fy.dart';
import '../mascot/mascot_assets.dart';
import '../mascot/mascot_config.dart';
import '../mascot/mascot_widget.dart';
import '../panel/panel_view.dart';
import '../providers/config_provider.dart';
import '../providers/focus_provider.dart';
import '../providers/schedule_provider.dart';
import '../schedule/academic_calendar.dart';
import '../schedule/course_timetable.dart';
import '../toolbox/drop_hub_mini_shelf.dart';
import '../toolbox/drop_hub_service.dart';
import 'pet_lines.dart';

/// 桌宠窗口内容：角色 + 气泡 + 手势。
///
/// 交互约定：
/// - 单击：说一句话，4 秒收起
/// - 拖动：移动窗口，停止后保存位置
/// - 双击：点击穿透测试，8 秒后自动恢复
/// - 右键或触屏长按：打开菜单
class PetShell extends StatefulWidget {
  const PetShell({super.key});

  @override
  State<PetShell> createState() => _PetShellState();
}

class _PetShellState extends State<PetShell> with WindowListener {
  String? _line;
  Timer? _lineTimer;
  Timer? _saveTimer;
  Timer? _scheduleReminderTimer;
  String? _lastScheduleReminderKey;

  TrayService? _tray;
  HotkeyService? _hotkeys;
  FullscreenWatcher? _watcher;

  bool _userHidden = false;
  bool _autoHidden = false;
  bool _autostart = false;

  /// 单窗口三形态：桌宠 / 桌宠+侧边中转抽屉 / 完整面板。
  bool _panelMode = false;
  bool _shelfMode = false;
  bool _shelfAutoOpened = false;
  ShelfSide _shelfSide = ShelfSide.left;
  bool _lastDraggingOver = false;
  Timer? _shelfRetractTimer;
  int _panelInitialTab = 0;
  bool _openDropHubOnPanel = false;
  int _lastDropSignal = 0;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    context.read<FocusProvider>().addListener(_onFocusChanged);
    context.read<DropHubService>().addListener(_onDropHubChanged);
    _scheduleReminderTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _checkCourseReminder(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_showStartupGreeting());
      _setupSystem();
    });
  }

  Future<void> _showStartupGreeting() async {
    final tone = context.read<ConfigProvider>().tone;
    if (tone == MascotTone.silent) return;
    String? calendarLine;
    try {
      final calendar = await AcademicCalendar.loadBundled();
      final energetic =
          tone == MascotTone.lively ||
          (tone == MascotTone.mixed && DateTime.now().second.isEven);
      calendarLine = calendar.greetingForDate(
        DateTime.now(),
        energetic: energetic,
      );
    } catch (_) {
      // Optional asset: fall back to standard time-of-day greeting.
    }
    if (!mounted) return;
    final moment = PetLines.greetingForHour(DateTime.now().hour);
    final line = calendarLine ?? PetLines.pick(moment, tone);
    if (line != null) _say(line);
  }

  /// 托盘、热键、全屏检测。
  Future<void> _setupSystem() async {
    _autostart = await AutostartService.isEnabled();
    if (!mounted) return;
    setState(() {});

    _watcher = FullscreenWatcher((fullscreen) {
      // 面板是用户主动打开的工作界面，不跟着前台窗口收起
      if (_panelMode) return;
      _autoHidden = fullscreen;
      _syncVisibility();
    })..start();

    _hotkeys = HotkeyService();
    await _hotkeys!.init(
      onToggle: _toggleUserHidden,
      onFocus: _toggleFocusHotkey,
    );

    _tray = TrayService(
      onToggleVisibility: _toggleUserHidden,
      onToggleFocus: _toggleFocusHotkey,
      onOpenPanel: _openPanel,
      onQuit: _quit,
      focusLabel: () => _focusLabel(context.read<FocusProvider>()),
    );
    await _tray!.init();
  }

  String _focusLabel(FocusProvider focus) {
    if (!focus.active) return '开始专注';
    return focus.running ? '暂停专注' : '继续专注';
  }

  // ── 面板形态 ──

  /// 桌宠/抽屉 → 面板：先记住桌宠位置（仅纯桌宠态下更新），再把窗口原地放大。
  Future<void> _openPanel({int initialTab = 0, bool openDropHub = false}) async {
    if (_panelMode) return;
    _shelfRetractTimer?.cancel();
    if (!_shelfMode) {
      await _savePosition();
    }
    if (!mounted) return;
    // 先置位再改窗口几何，避免中间的移动事件被当成桌宠拖动落盘
    setState(() {
      _line = null;
      _shelfMode = false;
      _shelfAutoOpened = false;
      _panelInitialTab = initialTab;
      _openDropHubOnPanel = openDropHub;
      _panelMode = true;
    });
    await WindowService.instance.enterPanel();
  }

  /// 桌宠 → 侧边中转抽屉：自动朝屏幕内侧展开，不打断当前桌面工作流。
  Future<void> _openShelf({bool autoOpened = false}) async {
    if (_panelMode) return;
    _shelfRetractTimer?.cancel();
    if (_shelfMode) {
      _shelfAutoOpened = autoOpened;
      return;
    }
    await _savePosition();
    if (!mounted) return;
    final position = context.read<ConfigProvider>().position;
    setState(() {
      _shelfMode = true;
      _shelfAutoOpened = autoOpened;
    });
    final side = await WindowService.instance.enterDropShelf(position);
    if (!mounted) return;
    setState(() => _shelfSide = side);
  }

  /// 侧边中转抽屉 → 纯桌宠态。
  Future<void> _closeShelf() async {
    _shelfRetractTimer?.cancel();
    if (!_shelfMode || _panelMode) return;
    final position = context.read<ConfigProvider>().position;
    await WindowService.instance.restorePet(position);
    if (!mounted) return;
    setState(() {
      _shelfMode = false;
      _shelfAutoOpened = false;
    });
  }

  /// 面板 → 桌宠：缩回小窗并回到上次位置。
  Future<void> _closePanel() async {
    if (!mounted) return;
    final position = context.read<ConfigProvider>().position;
    await WindowService.instance.restorePet(position);
    if (!mounted) return;
    setState(() {
      _panelMode = false;
      _panelInitialTab = 0;
      _openDropHubOnPanel = false;
    });
    // 从托盘打开面板时桌宠可能还是隐藏状态，收回后按原状态处理
    await _syncVisibility();
  }

  Future<void> _setAutostart(bool enabled) async {
    _autostart = enabled;
    await AutostartService.setEnabled(enabled);
    if (mounted) setState(() {});
  }

  /// 用户主动隐藏与全屏自动隐藏取并集，任一为真就收起窗口。
  Future<void> _syncVisibility() async {
    final visible = !_userHidden && !_autoHidden;
    if (!visible) {
      await windowManager.hide();
      return;
    }
    await windowManager.show();
    // 面板不是悬浮物，不抢置顶
    if (!_panelMode) await windowManager.setAlwaysOnTop(true);
  }

  void _toggleUserHidden() {
    _userHidden = !_userHidden;
    _syncVisibility();
  }

  void _toggleFocusHotkey() {
    final focus = context.read<FocusProvider>();
    if (focus.active) {
      focus.toggle();
    } else {
      focus.start();
    }
  }

  Future<void> _quit() async {
    await _savePosition();
    _watcher?.stop();
    await _hotkeys?.dispose();
    await _tray?.dispose();
    await WindowService.instance.quit();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    context.read<FocusProvider>().removeListener(_onFocusChanged);
    context.read<DropHubService>().removeListener(_onDropHubChanged);
    _watcher?.stop();
    _hotkeys?.dispose();
    _tray?.dispose();
    _lineTimer?.cancel();
    _saveTimer?.cancel();
    _shelfRetractTimer?.cancel();
    _scheduleReminderTimer?.cancel();
    super.dispose();
  }

  /// 监听文件拖入状态：靠近飞扬娘瞬间展开侧边中转抽屉并引导用户，
  /// 松手后留在轻抽屉里而不是强行打开完整面板。
  void _onDropHubChanged() {
    if (!mounted) return;
    final hub = context.read<DropHubService>();

    final dragging = hub.isDraggingOver;
    if (dragging != _lastDraggingOver) {
      _lastDraggingOver = dragging;
      if (!_panelMode) {
        if (dragging) {
          final count = hub.draggingFileCount;
          _say(count > 0 ? '丢进来喵~ 松手即可复制暂存 $count 个文件！' : '丢进来喵~ 松手即可复制暂存！');
          unawaited(_openShelf(autoOpened: true));
        } else if (_shelfMode && _shelfAutoOpened && hub.stash.isEmpty) {
          _shelfRetractTimer?.cancel();
          _shelfRetractTimer = Timer(const Duration(milliseconds: 300), () {
            if (mounted &&
                !context.read<DropHubService>().isDraggingOver &&
                context.read<DropHubService>().stash.isEmpty &&
                _shelfAutoOpened) {
              unawaited(_closeShelf());
            }
          });
        }
      }
    }

    if (hub.dropSignal == _lastDropSignal) return;
    _lastDropSignal = hub.dropSignal;
    if (!_panelMode) {
      final count = hub.lastDroppedBatch.length;
      _shelfAutoOpened = false;
      _say('已复制暂存 $count 个文件~');
      unawaited(_openShelf(autoOpened: false));
    }
  }

  void _onFocusChanged() {
    if (!mounted) return;
    final event = context.read<FocusProvider>().consumeEvent();
    if (event == null) return;
    final moment = switch (event) {
      FocusEvent.focusStarted => PetMoment.focusStart,
      FocusEvent.focusFinished => PetMoment.focusDone,
      FocusEvent.restFinished => PetMoment.breakTime,
      FocusEvent.stopped => PetMoment.tap,
    };
    final line = PetLines.pick(moment, context.read<ConfigProvider>().tone);
    if (line != null) _say(line);
    _tray?.refreshMenu();
  }

  void _checkCourseReminder() {
    if (!mounted || _panelMode || _userHidden || _autoHidden || _line != null) {
      return;
    }
    final config = context.read<ConfigProvider>();
    if (config.tone == MascotTone.silent) return;

    final now = DateTime.now();
    final upcoming = context.read<ScheduleProvider>().nextClassAt(now);
    if (upcoming == null ||
        !CampusCourseTimetable.isWithinReminderWindow(upcoming, now) ||
        upcoming.reminderKey == _lastScheduleReminderKey) {
      return;
    }

    _lastScheduleReminderKey = upcoming.reminderKey;
    _say(
      '${CampusCourseTimetable.reminderLeadTime.inMinutes} 分钟后有课：'
      '${upcoming.course.name} · '
      '${CampusCourseTimetable.formatTime(upcoming.startsAt)}',
    );
  }

  /// 拖动过程中会持续触发，停止 500ms 后再落盘。
  @override
  void onWindowMove() {
    // 面板或中转抽屉拖的是同一个窗口，别把它的坐标记成纯桌宠位置
    if (_panelMode || _shelfMode) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _savePosition);
  }

  Future<void> _savePosition() async {
    if (!mounted || _panelMode || _shelfMode) return;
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
    final line = PetLines.pick(
      PetMoment.tap,
      context.read<ConfigProvider>().tone,
    );
    if (line != null) _say(line);
  }

  /// 拖动开始时说一句，只在没有其它气泡时插话，避免打断。
  void _onDragStart() {
    windowManager.startDragging();
    if (_line != null) return;
    final line = PetLines.pick(
      PetMoment.drag,
      context.read<ConfigProvider>().tone,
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

  List<PopupMenuEntry<String>> _menuItems(
    ConfigProvider config,
    FocusProvider focus,
  ) {
    final colors = FyColors.of(context);

    PopupMenuItem<String> row(
      String value,
      String label,
      String current, {
      bool enabled = true,
    }) {
      return PopupMenuItem<String>(
        value: enabled ? value : null,
        enabled: enabled,
        height: 36,
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: FyType.text(13, color: colors.ink)),
            ),
            const SizedBox(width: 8),
            Text(
              current,
              style: FyType.mono(10, color: colors.dim, spacing: 0.5),
            ),
          ],
        ),
      );
    }

    final focusRunning = focus.running;
    final focusValue = focus.active ? 'focusToggle' : 'focusStart';
    final focusLabel = focus.active ? (focusRunning ? '暂停' : '继续') : '开始专注';
    final focusCurrent = focus.active ? focus.clock : '${focus.focusMinutes} 分';
    final secondary = focus.active
        ? row('focusStop', '结束本轮', focus.phaseLabel)
        : row('duration', '专注时长', '${focus.focusMinutes} 分');

    return [
      row('pose', '换姿态', config.pose.label),
      row('tone', '换台词', config.tone.label),
      row(focusValue, focusLabel, focusCurrent),
      secondary,
      row('panel', '打开面板', ''),
      row('autostart', '开机自启', _autostart ? '开' : '关'),
      row('theme', '切换主题', config.themeMode.name),
      row('quit', '退出', ''),
    ];
  }

  Future<void> _cyclePose(ConfigProvider config) async {
    final values = MascotPose.values;
    final next = values[(config.pose.index + 1) % values.length];
    await config.setPose(next);
    _say('姿态：${next.label}');
  }

  Future<void> _cycleTone(ConfigProvider config) async {
    final values = MascotTone.values;
    final next = values[(config.tone.index + 1) % values.length];
    await config.setTone(next);
    _say('台词：${next.label}');
  }

  Future<void> _showMenu() async {
    final config = context.read<ConfigProvider>();
    final focus = context.read<FocusProvider>();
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
      items: _menuItems(config, focus),
    );
    if (!mounted || value == null) return;

    switch (value) {
      case 'pose':
        await _cyclePose(config);
        break;
      case 'tone':
        await _cycleTone(config);
        break;
      case 'focusStart':
        focus.start();
        break;
      case 'focusToggle':
        focus.toggle();
        break;
      case 'focusStop':
        focus.stop();
        break;
      case 'duration':
        await focus.cycleFocusMinutes();
        break;
      case 'panel':
        await _openPanel();
        break;
      case 'through':
        await _testClickThrough();
        break;
      case 'autostart':
        await _setAutostart(!_autostart);
        _say(_autostart ? '已设为开机自启' : '已取消开机自启');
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
        await _quit();
        break;
    }
  }

  /// 专注时强制工作态，休息时强制咖啡态，其余跟随用户选择。
  MascotPose _effectivePose(ConfigProvider config, FocusProvider focus) {
    return switch (focus.phase) {
      FocusPhase.focus => MascotPose.cool,
      FocusPhase.rest => MascotPose.coffee,
      FocusPhase.idle => config.pose,
    };
  }

  Widget _buildPetArea(
    BuildContext context,
    ConfigProvider config,
    FocusProvider focus,
    FyColors colors,
    int stashCount,
  ) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _poke,
      onLongPress: _showMenu,
      onDoubleTap: _testClickThrough,
      onPanStart: (_) => _onDragStart(),
      onSecondaryTap: _showMenu,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.bottomCenter,
            child: IgnorePointer(
              child: _Breathe(
                child: MascotWidget.pose(
                  _effectivePose(config, focus),
                  slot: MascotSlot.home,
                  height: 240 * config.scale,
                ),
              ),
            ),
          ),
          if (!_shelfMode && stashCount > 0)
            Positioned(
              right: 8,
              bottom: 8,
              child: GestureDetector(
                onTap: () => unawaited(_openShelf(autoOpened: false)),
                child: Container(
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 32),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.panel,
                    border: Border.all(color: colors.accent),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.inbox_outlined,
                        size: 14,
                        color: colors.accentInk,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$stashCount',
                        style: FyType.mono(11, color: colors.accentInk),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (focus.active)
            Positioned(
              left: 6,
              right: 6,
              top: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colors.panel,
                  border: Border.all(color: colors.rule),
                ),
                child: Row(
                  children: [
                    Text(
                      focus.running
                          ? (focus.phase == FocusPhase.focus
                                ? '// FOCUS'
                                : '// REST')
                          : '// PAUSED',
                      style: FyType.mono(
                        9,
                        color: focus.running ? colors.accentInk : colors.dim,
                        spacing: 1,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      focus.clock,
                      style: FyType.mono(13, color: colors.ink, spacing: 0.5),
                    ),
                  ],
                ),
              ),
            ),
          Positioned(
            left: 6,
            right: 6,
            top: focus.active ? 50 : 6,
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
                            style: FyType.mono(
                              9,
                              color: colors.dim,
                              spacing: 1,
                            ),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final config = context.watch<ConfigProvider>();
    final focus = context.watch<FocusProvider>();
    final hub = context.watch<DropHubService>();
    final colors = FyColors.of(context);

    if (_panelMode) {
      return PanelView(
        autostart: _autostart,
        onToggleAutostart: _setAutostart,
        onClose: _closePanel,
        initialTab: _panelInitialTab,
        openDropHubOnStart: _openDropHubOnPanel,
      );
    }

    final petArea = _buildPetArea(
      context,
      config,
      focus,
      colors,
      hub.stash.length,
    );

    if (!_shelfMode) {
      return Material(
        color: WindowService.transparencyKeyColor,
        child: petArea,
      );
    }

    final shelf = SizedBox(
      width: WindowService.shelfWidth,
      height: WindowService.shelfSize.height,
      child: DropHubMiniShelf(
        onClose: () => unawaited(_closeShelf()),
        onOpenFullPanel: () => unawaited(
          _openPanel(initialTab: 1, openDropHub: true),
        ),
        onFeedback: _say,
      ),
    );

    return Material(
      color: WindowService.transparencyKeyColor,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _shelfSide == ShelfSide.left
            ? [
                shelf,
                SizedBox(
                  width: WindowService.petSize.width,
                  child: petArea,
                ),
              ]
            : [
                SizedBox(
                  width: WindowService.petSize.width,
                  child: petArea,
                ),
                shelf,
              ],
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
