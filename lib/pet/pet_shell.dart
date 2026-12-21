import 'dart:async';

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
import '../panel/panel_view.dart';
import '../plugins/chat_service.dart';
import '../plugins/plugin_registry.dart';
import '../providers/config_provider.dart';
import '../providers/focus_provider.dart';
import '../providers/schedule_provider.dart';
import '../schedule/academic_calendar.dart';
import '../schedule/course_timetable.dart';
import '../toolbox/drop_hub_mini_shelf.dart';
import '../toolbox/drop_hub_service.dart';
import 'director/pet_director.dart';
import 'director/pet_facts.dart';
import 'director/pet_performance.dart';
import 'renderer/pet_avatar_renderer.dart';
import 'renderer/sprite_avatar_renderer.dart';

/// 桌宠窗口外壳：负责系统事件转发、手势采集、右键菜单、气泡展示与单窗口三形态切换。
///
/// 交互约定：
/// - 单击（按部位区分头/脸/身）：由 [PetDirector] 挑选对应台词与表情动作（不顶掉重要提醒）
/// - 3 秒内连戳 ≥ 3 次（含快速连点）：触发连戳生气演出，不再被双击开面板抢先截获
/// - 拖动：移动窗口，停止后保存位置
/// - 双击（间隔 ≤ 300ms 且无第 3 次连点）：打开完整面板
/// - 右键或触屏长按：打开菜单
class PetShell extends StatefulWidget {
  const PetShell({
    super.key,
    this.avatarRenderer = const SpriteAvatarRenderer(),
  });

  /// 可插拔渲染后端：默认静态多姿态 WebP，未来可直接替换为 Live2D 渲染器。
  final PetAvatarRenderer avatarRenderer;

  @override
  State<PetShell> createState() => _PetShellState();
}

class _PetShellState extends State<PetShell> with WindowListener {
  late final PetDirector _director;
  late final PetTapArbiter _tapArbiter;
  late final ConfigProvider _config;
  late final FocusProvider _focus;
  late final DropHubService _dropHub;
  late final PluginService _plugins;
  ChatService? _chat;
  Timer? _saveTimer;
  Timer? _scheduleReminderTimer;
  String? _lastScheduleReminderKey;

  TrayService? _tray;
  HotkeyService? _hotkeys;
  FullscreenWatcher? _watcher;
  AcademicCalendar? _academicCalendar;
  String? _lastCalendarDateKey;
  String? _lastTrayMenuKey;

  bool _userHidden = false;
  bool _autoHidden = false;
  bool _suppressAutoHide = false;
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
  int _lastActivateSignal = 0;
  bool _quitting = false;

  @override
  void initState() {
    super.initState();
    _config = context.read<ConfigProvider>();
    _focus = context.read<FocusProvider>();
    _dropHub = context.read<DropHubService>();
    _plugins = context.read<PluginService>();
    _chat = Provider.of<ChatService?>(context, listen: false);
    final config = _config;
    final focus = _focus;
    _director = PetDirector(
      initialWorld: PetWorldState(
        now: DateTime.now(),
        tone: config.tone,
        basePose: config.pose,
        focusPhase: focus.phase,
        focusRunning: focus.running,
        bootGreetingEnabled: config.bootGreetingEnabled,
        courseReminderEnabled: config.courseReminderEnabled,
        focusPoseOverrideEnabled: config.focusPoseOverrideEnabled,
        lateNightSleepyEnabled: config.lateNightSleepyEnabled,
        hitZoneReactionsEnabled: config.hitZoneReactionsEnabled,
        rapidTapAngryEnabled: config.rapidTapAngryEnabled,
        dragReactionEnabled: config.dragReactionEnabled,
        animationsEnabled: config.petAnimationsEnabled,
        floatingEnabled: config.petFloatingEnabled,
        silentCourseReminderEnabled: config.silentCourseReminderEnabled,
      ),
    )..addListener(_onDirectorChanged);
    _tapArbiter = PetTapArbiter(
      onSingleTap: (zone) {
        if (!mounted) return;
        unawaited(_director.dispatch(PetEvent(PetEventType.tap, hitZone: zone)));
      },
      onDoubleTap: () {
        if (!mounted) return;
        unawaited(_openPanel());
      },
      onRapidTap: (zone, streak) {
        if (!mounted) return;
        unawaited(
          _director.dispatch(
            PetEvent(
              PetEventType.rapidTap,
              hitZone: zone,
              tapStreak: streak,
            ),
          ),
        );
      },
    );

    windowManager.addListener(this);
    _config.addListener(_syncWorldFromProviders);
    _focus.addListener(_onFocusChanged);
    _dropHub.addListener(_onDropHubChanged);
    _scheduleReminderTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _onMinuteTick(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_revealInitialPetWindow());
      unawaited(_bootDirector());
      _setupSystem();
    });
  }

  Future<void> _revealInitialPetWindow() async {
    if (_panelMode || _userHidden || _autoHidden) return;
    await WindowService.instance.showPetWindow();
  }

  void _onDirectorChanged() {
    if (mounted) setState(() {});
  }

  void _syncWorldFromProviders() {
    if (!mounted) return;
    final config = context.read<ConfigProvider>();
    final focus = context.read<FocusProvider>();
    final hub = context.read<DropHubService>();
    final now = DateTime.now();
    String? holidayGreeting;
    var updateGreeting = false;
    final calendar = _academicCalendar;
    if (calendar != null && config.tone != _director.world.tone) {
      final energetic =
          config.tone == MascotTone.lively ||
          (config.tone == MascotTone.mixed && now.second.isEven);
      holidayGreeting = calendar.greetingForDate(now, energetic: energetic);
      updateGreeting = true;
    }
    _director.updateWorld(
      tone: config.tone,
      basePose: config.pose,
      focusPhase: focus.phase,
      focusRunning: focus.running,
      isDraggingFileOver: hub.isDraggingOver,
      holidayGreeting: updateGreeting ? holidayGreeting : null,
      clearHolidayGreeting: updateGreeting && holidayGreeting == null,
      bootGreetingEnabled: config.bootGreetingEnabled,
      courseReminderEnabled: config.courseReminderEnabled,
      focusPoseOverrideEnabled: config.focusPoseOverrideEnabled,
      lateNightSleepyEnabled: config.lateNightSleepyEnabled,
      hitZoneReactionsEnabled: config.hitZoneReactionsEnabled,
      rapidTapAngryEnabled: config.rapidTapAngryEnabled,
      dragReactionEnabled: config.dragReactionEnabled,
      animationsEnabled: config.petAnimationsEnabled,
      floatingEnabled: config.petFloatingEnabled,
      silentCourseReminderEnabled: config.silentCourseReminderEnabled,
    );
  }

  Future<void> _syncCalendarForDate(DateTime now) async {
    final config = context.read<ConfigProvider>();
    final dateKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}'
        '-${now.day.toString().padLeft(2, '0')}';
    _lastCalendarDateKey = dateKey;
    bool isExamWeek = false;
    String? holidayKey;
    String? holidayGreeting;

    try {
      final calendar =
          _academicCalendar ?? await AcademicCalendar.loadBundled();
      _academicCalendar = calendar;
      final todayEvents = calendar.eventsOn(now);
      isExamWeek = todayEvents.any((e) => e.isExam);
      if (todayEvents.isNotEmpty) {
        holidayKey = todayEvents.first.key;
      }
      final energetic =
          config.tone == MascotTone.lively ||
          (config.tone == MascotTone.mixed && now.second.isEven);
      holidayGreeting = calendar.greetingForDate(now, energetic: energetic);
    } catch (_) {
      // Optional asset: fall back to standard time-of-day greeting.
    }
    if (!mounted) return;
    final focus = context.read<FocusProvider>();
    _director.updateWorld(
      tone: config.tone,
      basePose: config.pose,
      focusPhase: focus.phase,
      focusRunning: focus.running,
      isExamWeek: isExamWeek,
      holidayKey: holidayKey,
      clearHolidayKey: holidayKey == null,
      holidayGreeting: holidayGreeting,
      clearHolidayGreeting: holidayGreeting == null,
      bootGreetingEnabled: config.bootGreetingEnabled,
      courseReminderEnabled: config.courseReminderEnabled,
      focusPoseOverrideEnabled: config.focusPoseOverrideEnabled,
      lateNightSleepyEnabled: config.lateNightSleepyEnabled,
      hitZoneReactionsEnabled: config.hitZoneReactionsEnabled,
      rapidTapAngryEnabled: config.rapidTapAngryEnabled,
      dragReactionEnabled: config.dragReactionEnabled,
      animationsEnabled: config.petAnimationsEnabled,
      floatingEnabled: config.petFloatingEnabled,
      silentCourseReminderEnabled: config.silentCourseReminderEnabled,
    );
  }

  Future<void> _bootDirector() async {
    await _syncCalendarForDate(DateTime.now());
    if (!mounted) return;
    await _director.dispatch(const PetEvent(PetEventType.appBoot));
  }

  /// 托盘、热键、全屏检测。
  Future<void> _setupSystem() async {
    _autostart = await AutostartService.isEnabled();
    if (!mounted) return;
    setState(() {});

    _watcher = FullscreenWatcher((fullscreen) {
      if (!fullscreen) {
        _suppressAutoHide = false;
      }
      // 面板是用户主动打开的工作界面，不跟着前台窗口收起
      if (_panelMode) {
        _autoHidden = false;
        _refreshTrayMenuIfNeeded();
        return;
      }
      _autoHidden = fullscreen && !_suppressAutoHide;
      _syncVisibility();
      _refreshTrayMenuIfNeeded();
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
      toggleLabel: _toggleLabel,
    );
    await _tray!.init();
    await windowManager.setPreventClose(true);
    if (!mounted) return;
    _lastTrayMenuKey =
        '${_focusLabel(context.read<FocusProvider>())}|${_toggleLabel()}';
  }

  String _focusLabel(FocusProvider focus) {
    if (!focus.active) return '开始专注';
    return focus.running ? '暂停专注' : '继续专注';
  }

  String _toggleLabel() {
    if (_userHidden) return '显示桌宠';
    if (_autoHidden) return '显示桌宠（全屏暂隐）';
    return '隐藏到托盘';
  }

  void _refreshTrayMenuIfNeeded() {
    final tray = _tray;
    if (tray == null || !mounted) return;
    final key =
        '${_focusLabel(context.read<FocusProvider>())}|${_toggleLabel()}';
    if (key == _lastTrayMenuKey) return;
    _lastTrayMenuKey = key;
    unawaited(tray.refreshMenu());
  }

  // ── 面板形态 ──

  /// 桌宠/抽屉 → 面板：先记住桌宠位置（仅纯桌宠态下更新），再把窗口原地放大。
  Future<void> _openPanel({int initialTab = 0, bool openDropHub = false}) async {
    if (_panelMode) return;
    _tapArbiter.cancel();
    _shelfRetractTimer?.cancel();
    if (!_shelfMode) {
      await _savePosition();
    }
    if (!mounted) return;
    _director.clearActivePerformance();
    // 先置位再改窗口几何，避免中间的移动事件被当成桌宠拖动落盘
    final anchorPos = context.read<ConfigProvider>().position;
    setState(() {
      _shelfMode = false;
      _shelfAutoOpened = false;
      _panelInitialTab = initialTab;
      _openDropHubOnPanel = openDropHub;
      _panelMode = true;
    });
    await WindowService.instance.enterPanel(anchorPosition: anchorPos);
  }

  /// 桌宠 → 侧边中转抽屉：自动朝屏幕内侧展开，不打断当前桌面工作流。
  Future<void> _openShelf({bool autoOpened = false}) async {
    if (_panelMode) return;
    _tapArbiter.cancel();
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
    _director.refreshClock();
    // 从托盘打开面板时桌宠可能还是隐藏状态，收回后按原状态处理
    await _syncVisibility();
    _onMinuteTick();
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
    if (_panelMode) {
      await windowManager.show();
    } else {
      await WindowService.instance.showPetWindow();
    }
    _checkCourseReminder();
  }

  void _toggleUserHidden() {
    if (_userHidden) {
      _userHidden = false;
    } else if (_autoHidden) {
      // 全屏暂隐期间点击托盘/热键：立即显身而不是悄悄埋下 _userHidden 陷阱。
      _autoHidden = false;
      _suppressAutoHide = true;
    } else {
      _userHidden = true;
    }
    _syncVisibility();
    _refreshTrayMenuIfNeeded();
  }

  void _toggleFocusHotkey() {
    final focus = context.read<FocusProvider>();
    if (focus.active) {
      focus.toggle();
    } else {
      focus.start();
    }
  }

  @override
  void onWindowClose() {
    if (_quitting) return;
    if (_panelMode) {
      unawaited(_closePanel());
      return;
    }
    unawaited(_quit());
  }

  Future<void> _quit() async {
    if (_quitting) return;
    _quitting = true;
    _saveTimer?.cancel();
    _shelfRetractTimer?.cancel();
    _scheduleReminderTimer?.cancel();
    _watcher?.stop();
    // 取消所有插件运行，避免留下孤儿 worker 进程（原来由 DropHubService 负责去水印 worker）。
    _plugins.cancelAllRuns();
    // 对话服务：先关 stdin 等插件清理自己的子进程，2 秒宽限后按进程树强杀。
    final chat = _chat;
    if (chat != null) {
      try {
        await chat
            .shutdown()
            .timeout(const Duration(milliseconds: 2800));
      } catch (_) {}
    }

    // 先保存位置并立刻隐藏窗口，让用户点击「退出」后视觉上立即响应。
    try {
      await _savePosition().timeout(const Duration(milliseconds: 300));
    } catch (_) {}
    try {
      await windowManager.hide().timeout(const Duration(milliseconds: 200));
    } catch (_) {}

    // 并行清理热键、托盘与关闭拦截，且加超时兜底，避免单个系统插件阻塞退出。
    await Future.wait([
      if (_hotkeys != null)
        _hotkeys!
            .dispose()
            .timeout(const Duration(milliseconds: 500))
            .catchError((_) {}),
      if (_tray != null)
        _tray!
            .dispose()
            .timeout(const Duration(milliseconds: 500))
            .catchError((_) {}),
      windowManager
          .setPreventClose(false)
          .timeout(const Duration(milliseconds: 300))
          .catchError((_) {}),
    ]);
    await WindowService.instance.quit();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    _config.removeListener(_syncWorldFromProviders);
    _focus.removeListener(_onFocusChanged);
    _dropHub.removeListener(_onDropHubChanged);
    _director.removeListener(_onDirectorChanged);
    _director.dispose();
    _tapArbiter.dispose();
    _watcher?.stop();
    _hotkeys?.dispose();
    _tray?.dispose();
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
    if (hub.activateSignal != _lastActivateSignal) {
      _lastActivateSignal = hub.activateSignal;
      _userHidden = false;
      _autoHidden = false;
      _suppressAutoHide = false;
      unawaited(_syncVisibility());
      _refreshTrayMenuIfNeeded();
      if (!_panelMode) {
        unawaited(
          _director.sayNotice(
            '我在这里哦~',
            priority: PetPriority.system,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
    _director.updateWorld(isDraggingFileOver: hub.isDraggingOver);

    final dragging = hub.isDraggingOver;
    if (dragging != _lastDraggingOver) {
      _lastDraggingOver = dragging;
      if (!_panelMode) {
        if (dragging) {
          unawaited(
            _director.dispatch(
              PetEvent(
                PetEventType.fileDragEnter,
                payload: {'count': hub.draggingFileCount},
              ),
            ),
          );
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
      unawaited(
        _director.dispatch(
          PetEvent(PetEventType.fileDropped, payload: {'count': count}),
        ),
      );
      unawaited(_openShelf(autoOpened: false));
    }
  }

  void _onFocusChanged() {
    if (!mounted) return;
    final focus = _focus;
    if (_director.world.focusPhase != focus.phase ||
        _director.world.focusRunning != focus.running) {
      _director.updateWorld(
        focusPhase: focus.phase,
        focusRunning: focus.running,
      );
    }
    _refreshTrayMenuIfNeeded();
    final event = focus.consumeEvent();
    if (event == null) return;
    final eventType = switch (event) {
      FocusEvent.focusStarted => PetEventType.focusStarted,
      FocusEvent.focusFinished => PetEventType.focusFinished,
      FocusEvent.restFinished => PetEventType.restFinished,
      FocusEvent.stopped => PetEventType.focusStopped,
    };
    unawaited(_director.dispatch(PetEvent(eventType)));
  }

  void _onMinuteTick() {
    if (!mounted) return;
    _director.refreshClock();
    final now = DateTime.now();
    final dateKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}'
        '-${now.day.toString().padLeft(2, '0')}';
    if (_lastCalendarDateKey != null && dateKey != _lastCalendarDateKey) {
      unawaited(_syncCalendarForDate(now));
    }
    _checkCourseReminder();
  }

  void _checkCourseReminder() {
    if (!mounted || _panelMode || _userHidden || _autoHidden) return;
    final config = context.read<ConfigProvider>();
    final allowInSilent =
        config.tone == MascotTone.silent && config.silentCourseReminderEnabled;
    if (!config.courseReminderEnabled ||
        (config.tone == MascotTone.silent && !allowInSilent)) {
      return;
    }

    final now = DateTime.now();
    final upcoming = context.read<ScheduleProvider>().nextClassAt(now);
    if (upcoming == null ||
        !CampusCourseTimetable.isWithinReminderWindow(upcoming, now) ||
        upcoming.reminderKey == _lastScheduleReminderKey) {
      return;
    }

    _lastScheduleReminderKey = upcoming.reminderKey;
    final diff = upcoming.startsAt.difference(now);
    final remainingMinutes = (diff.inSeconds / 60).ceil().clamp(1, 999);
    final leadText = diff.inSeconds <= 60
        ? '马上要上课了：'
        : '$remainingMinutes 分钟后有课：';
    final reminderText =
        '$leadText'
        '${upcoming.course.name} · '
        '${CampusCourseTimetable.formatTime(upcoming.startsAt)}';
    unawaited(
      _director.dispatch(
        PetEvent(
          PetEventType.courseReminder,
          payload: {'text': reminderText},
        ),
      ),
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

  void _onTapUp(TapUpDetails details) {
    final box = context.findRenderObject() as RenderBox?;
    final zone = box == null
        ? PetHitZone.unknown
        : widget.avatarRenderer.hitTest(details.localPosition, box.size);
    final config = context.read<ConfigProvider>();
    _tapArbiter.registerTap(
      zone,
      rapidTapEnabled:
          config.rapidTapAngryEnabled && config.tone != MascotTone.silent,
      doubleTapEnabled: config.doubleTapPanelEnabled,
    );
  }

  /// 拖动开始时说一句，避免打断高优先级提醒；中转站展开时禁止从桌宠侧拖动以免位置回弹。
  void _onDragStart() {
    _tapArbiter.cancel();
    if (_shelfMode) {
      unawaited(
        _director.sayNotice(
          '收起中转站后可调整桌宠位置',
          priority: PetPriority.system,
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }
    windowManager.startDragging();
    unawaited(_director.dispatch(const PetEvent(PetEventType.dragStart)));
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
              child: Text(
                label,
                style: FyType.text(13, color: enabled ? colors.ink : colors.dim),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              current,
              style: FyType.mono(
                10,
                color: enabled ? colors.dim : colors.gray,
                spacing: 0.5,
              ),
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
    final poseOverride = _director.poseOverride;
    final poseLocked = poseOverride.isActive;
    final poseHint = poseOverride.menuHint;

    return [
      row('pose', '换姿态', poseHint, enabled: !poseLocked),
      row('tone', '换台词', '${config.tone.label} ▸'),
      row(focusValue, focusLabel, focusCurrent),
      secondary,
      row('shelf', '打开中转站', ''),
      row('panel', '打开面板', ''),
      row('hide', '隐藏到托盘', ''),
      row('quit', '退出', ''),
    ];
  }

  Future<void> _showPoseMenu(
    ConfigProvider config,
    RelativeRect position,
  ) async {
    final colors = FyColors.of(context);
    final currentOverride = _director.poseOverride;
    final selected = await showMenu<MascotPose>(
      context: context,
      position: position,
      items: [
        if (currentOverride.isActive)
          PopupMenuItem<MascotPose>(
            enabled: false,
            height: 28,
            child: Text(
              '当前正处于${currentOverride.shortLabel}，下面改的是默认姿态',
              style: FyType.mono(9.5, color: colors.gray),
            ),
          ),
        for (final pose in MascotPose.values)
          PopupMenuItem<MascotPose>(
            value: pose,
            height: 30,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    pose.label,
                    style: FyType.text(
                      12.5,
                      weight: pose == config.pose ? 600 : 400,
                      color: pose == config.pose
                          ? colors.accentInk
                          : colors.ink,
                    ),
                  ),
                ),
                if (pose == config.pose) ...[
                  Text(
                    '默认',
                    style: FyType.mono(9, color: colors.accentInk),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.check, size: 14, color: colors.accentInk),
                ],
              ],
            ),
          ),
      ],
    );
    if (!mounted || selected == null) return;
    await config.setPose(selected);
    _director.updateWorld(basePose: selected);
    final override = _director.poseOverride;
    if (override.isActive) {
      await _director.sayNotice(
        '默认姿态：${selected.label}（${override.shortLabel}中暂显示${override.displayPose.label}）',
        priority: PetPriority.system,
        allowWhenSilent: false,
        forceOverride: true,
      );
    } else {
      await _director.sayNotice(
        '姿态：${selected.label}',
        priority: PetPriority.system,
        allowWhenSilent: false,
        forceOverride: true,
      );
    }
  }

  Future<void> _showToneMenu(
    ConfigProvider config,
    RelativeRect position,
  ) async {
    final colors = FyColors.of(context);
    final selected = await showMenu<MascotTone>(
      context: context,
      position: position,
      items: [
        for (final tone in MascotTone.values)
          PopupMenuItem<MascotTone>(
            value: tone,
            height: 34,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tone.label,
                    style: FyType.text(
                      13,
                      weight: tone == config.tone ? 600 : 400,
                      color: tone == config.tone
                          ? colors.accentInk
                          : colors.ink,
                    ),
                  ),
                ),
                if (tone == config.tone)
                  Icon(Icons.check, size: 14, color: colors.accentInk),
              ],
            ),
          ),
      ],
    );
    if (!mounted || selected == null) return;
    await config.setTone(selected);
    await _director.sayNotice(
      selected == MascotTone.silent
          ? '已关闭说话（文件/操作仍提示）'
          : '台词：${selected.label}',
      priority: PetPriority.system,
      duration: selected == MascotTone.silent
          ? const Duration(seconds: 3)
          : const Duration(seconds: 4),
      allowWhenSilent: selected == MascotTone.silent,
      forceOverride: true,
    );
  }

  Future<void> _showMenu() async {
    _tapArbiter.cancel();
    _director.refreshClock();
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
        await _showPoseMenu(config, position);
        break;
      case 'tone':
        await _showToneMenu(config, position);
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
      case 'shelf':
        await _openShelf(autoOpened: false);
        break;
      case 'panel':
        await _openPanel();
        break;
      case 'hide':
        _toggleUserHidden();
        break;
      case 'quit':
        await _quit();
        break;
    }
  }

  Widget _buildPetArea(
    BuildContext context,
    ConfigProvider config,
    FocusProvider focus,
    FyColors colors,
    int stashCount,
  ) {
    final avatarState = _director.resolveAvatarState(scale: config.scale);
    final activeLine = _director.activeLine;
    final lineHighlighted = _director.isLineHighlighted;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapUp: _onTapUp,
      onLongPress: _showMenu,
      onPanStart: (_) => _onDragStart(),
      onSecondaryTap: _showMenu,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.bottomCenter,
            child: IgnorePointer(
              child: widget.avatarRenderer.build(context, avatarState),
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
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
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
            ),
          Positioned(
            left: 6,
            right: 6,
            top: focus.active ? 44 : 6,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: AnimatedSwitcher(
                duration: config.petAnimationsEnabled
                    ? Fy.d(context, Fy.come)
                    : Duration.zero,
                reverseDuration: config.petAnimationsEnabled
                    ? Fy.d(context, Fy.come)
                    : Duration.zero,
                switchInCurve: Fy.snap,
                switchOutCurve: Fy.mech.flipped,
                transitionBuilder: (child, animation) => AnimatedBuilder(
                  animation: animation,
                  builder: (context, child) => ClipRect(
                    clipper: FyFractionClipper(animation.value),
                    child: Opacity(opacity: animation.value, child: child),
                  ),
                  child: child,
                ),
                child: activeLine == null
                    ? const SizedBox.shrink()
                    : Container(
                        key: ValueKey<String>(
                          '${_director.beatRevision}:$activeLine',
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: colors.panel,
                          border: lineHighlighted
                              ? Border(
                                  top: BorderSide(color: colors.accent),
                                  right: BorderSide(color: colors.accent),
                                  bottom: BorderSide(color: colors.accent),
                                  left: BorderSide(
                                    color: colors.accent,
                                    width: 3,
                                  ),
                                )
                              : Border.all(color: colors.rule),
                        ),
                        child: Text(
                          activeLine,
                          style: FyType.text(
                            12.5,
                            color: colors.ink,
                            height: 1.35,
                          ),
                        ),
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
    if (_panelMode) {
      return PanelView(
        autostart: _autostart,
        onToggleAutostart: _setAutostart,
        onClose: _closePanel,
        initialTab: _panelInitialTab,
        openDropHubOnStart: _openDropHubOnPanel,
      );
    }

    final config = context.watch<ConfigProvider>();
    final focus = context.watch<FocusProvider>();
    final hub = context.watch<DropHubService>();
    final colors = FyColors.of(context);

    // 桌宠↔抽屉切换必须保持 widget 树结构恒定：条件地插入/移除或重排子树
    // 会触发 Flutter 3.50 语义碎片化的 debug 断言（!semantics.parentDataDirty
    // 在 flushSemantics 抛异常 → 整帧中断 → 表面停在旧帧，抽屉态整面黑屏）。
    // 这里始终同时挂载桌宠与抽屉（抽屉用 Offstage 隐藏），只改位置与可见性。
    final shelfOnLeft = _shelfSide == ShelfSide.left;
    final petLeft = _shelfMode && shelfOnLeft ? WindowService.shelfWidth : 0.0;
    final shelfLeft = shelfOnLeft ? 0.0 : WindowService.petSize.width;

    return Material(
      color: WindowService.transparencyKeyColor,
      child: Stack(
        children: [
          Positioned(
            left: petLeft,
            top: 0,
            width: WindowService.petSize.width,
            height: WindowService.petSize.height,
            child: _buildPetArea(
              context,
              config,
              focus,
              colors,
              hub.stash.length,
            ),
          ),
          Positioned(
            left: shelfLeft,
            top: 0,
            width: WindowService.shelfWidth,
            height: WindowService.shelfSize.height,
            child: Offstage(
              offstage: !_shelfMode,
              child: DropHubMiniShelf(
                onClose: () => unawaited(_closeShelf()),
                onOpenFullPanel: () => unawaited(
                  _openPanel(initialTab: 1, openDropHub: true),
                ),
                onFeedback: (text) => unawaited(
                  _director.sayNotice(text, priority: PetPriority.system),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 统一仲裁单击、双击开面板与连续快戳，避免快速连戳 3 下时在第 2 下被双击抢先截获。
///
/// - 1 次点击：等待 [burstGap] 后触发单击；
/// - 2 次点击（间隔 ≤ [burstGap]）：
///   - 若关闭了连戳生气（或处于静音模式），立即触发双击打开面板；
///   - 否则再等待 [burstGap] 确认无第 3 次点击后再打开面板；
/// - 第 3 次及后续连击：取消开面板并立即派发连戳，直到静默 [burstGap] 后复位，
///   避免第 4、5 下重新被判定成双击。
@visibleForTesting
class PetTapArbiter {
  PetTapArbiter({
    required this.onSingleTap,
    required this.onDoubleTap,
    required this.onRapidTap,
    this.burstGap = const Duration(milliseconds: 300),
  });

  final void Function(PetHitZone zone) onSingleTap;
  final VoidCallback onDoubleTap;
  final void Function(PetHitZone zone, int streak) onRapidTap;
  final Duration burstGap;

  Timer? _timer;
  int _count = 0;
  PetHitZone _lastZone = PetHitZone.unknown;

  void registerTap(
    PetHitZone zone, {
    required bool rapidTapEnabled,
    bool doubleTapEnabled = true,
  }) {
    _timer?.cancel();
    _lastZone = zone;
    _count++;

    if (!rapidTapEnabled) {
      if (!doubleTapEnabled) {
        _reset();
        onSingleTap(zone);
        return;
      }
      if (_count >= 2) {
        _reset();
        onDoubleTap();
        return;
      }
      _timer = Timer(burstGap, () {
        final target = _lastZone;
        final count = _count;
        _reset();
        if (count >= 2) {
          onDoubleTap();
        } else {
          onSingleTap(target);
        }
      });
      return;
    }

    if (_count >= PetDirector.rapidTapThreshold) {
      final streak = _count;
      _timer = Timer(burstGap, _reset);
      onRapidTap(zone, streak);
      return;
    }

    _timer = Timer(burstGap, () {
      final count = _count;
      final target = _lastZone;
      _reset();
      if (count == 1) {
        onSingleTap(target);
      } else if (count == 2) {
        if (doubleTapEnabled) {
          onDoubleTap();
        } else {
          onSingleTap(target);
        }
      }
    });
  }

  void cancel() {
    _timer?.cancel();
    _reset();
  }

  void _reset() {
    _timer = null;
    _count = 0;
    _lastZone = PetHitZone.unknown;
  }

  void dispose() => cancel();
}
