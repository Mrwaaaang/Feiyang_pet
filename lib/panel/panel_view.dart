import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../fy/fy.dart';
import '../providers/config_provider.dart';
import '../providers/focus_provider.dart';
import '../providers/schedule_provider.dart';
import '../toolbox/toolbox_panel.dart';
import 'about_tab.dart';
import 'chat_tab.dart';
import 'focus_tab.dart';
import 'pet_guide_tab.dart';
import 'schedule_tab.dart';
import 'settings_tab.dart';

/// 面板：把桌宠窗原地放大成一块工作面板（单窗口多形态）。
///
/// 与桌宠共用同一棵 Provider 树，所以专注状态、配置、课表都是直接读的，
/// 不需要跨窗口同步。
class PanelView extends StatefulWidget {
  const PanelView({
    super.key,
    required this.autostart,
    required this.onToggleAutostart,
    required this.onClose,
    this.initialTab = 0,
    this.openDropHubOnStart = false,
  });

  final bool autostart;
  final ValueChanged<bool> onToggleAutostart;

  /// 收回成桌宠。
  final VoidCallback onClose;
  final int initialTab;
  final bool openDropHubOnStart;

  @override
  State<PanelView> createState() => _PanelViewState();
}

class _PanelViewState extends State<PanelView> {
  static const _items = [
    FyTabItem(en: 'schedule', zh: '课表'),
    FyTabItem(en: 'toolbox', zh: '工具箱'),
    FyTabItem(en: 'chat', zh: '对话'),
    FyTabItem(en: 'focus', zh: '专注'),
    FyTabItem(en: 'settings', zh: '设置'),
    FyTabItem(en: 'guide', zh: '互动说明'),
    FyTabItem(en: 'about', zh: '关于'),
  ];
  static const _chatTab = 2;
  static const _focusTab = 3;
  static const _settingsTab = 4;
  static const _guideTab = 5;

  late int _tab = widget.initialTab;
  Timer? _scheduleClockTimer;
  bool _openPluginsInToolbox = false;

  @override
  void initState() {
    super.initState();
    _scheduleClockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && _tab != _focusTab) setState(() {});
    });
  }

  @override
  void dispose() {
    _scheduleClockTimer?.cancel();
    super.dispose();
  }

  bool get _isEditingText =>
      FocusManager.instance.primaryFocus?.context?.widget is EditableText;

  void _stepWeek(ScheduleProvider schedule, int delta) {
    if (_tab != 0 || _isEditingText) return;
    if (schedule.courses.isEmpty) return;
    final target = (schedule.currentWeek + delta).clamp(
      1,
      schedule.maxSelectableWeek,
    );
    if (target != schedule.currentWeek) {
      unawaited(schedule.setCurrentWeek(target));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final config = context.watch<ConfigProvider>();
    final schedule = context.watch<ScheduleProvider>();
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _stepWeek(schedule, -1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _stepWeek(schedule, 1),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: c.paper,
          body: ColoredBox(
            color: c.paper,
            child: FyGround(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _compactRail(context),
                  Expanded(
                    child: Column(
                      children: [
                        _dragArea(
                          FyTopBar(
                            en: _items[_tab].en,
                            title: _items[_tab].zh,
                            leading: FyIconButton(
                              icon: Icons.arrow_back,
                              label: '收起为桌宠',
                              onTap: widget.onClose,
                            ),
                            actions: [
                              Selector<FocusProvider,
                                  ({bool active, bool running, FocusPhase phase})>(
                                selector: (_, f) => (
                                  active: f.active,
                                  running: f.running,
                                  phase: f.phase,
                                ),
                                builder: (_, state, __) {
                                  if (!state.active) {
                                    return const SizedBox.shrink();
                                  }
                                  if (!state.running) {
                                    return const FyTag(
                                      '已暂停',
                                      tone: FyTone.warn,
                                    );
                                  }
                                  return FyTag(
                                    state.phase == FocusPhase.rest
                                        ? '休息中'
                                        : '专注中',
                                    tone: FyTone.accent,
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: Fy.d(context, Fy.wipe),
                            reverseDuration: Fy.d(context, Fy.row),
                            switchInCurve: Fy.snap,
                            switchOutCurve: Fy.ease,
                            layoutBuilder: (currentChild, previousChildren) =>
                                Stack(
                                  alignment: Alignment.topLeft,
                                  children: [
                                    ...previousChildren,
                                    if (currentChild != null) currentChild,
                                  ],
                                ),
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                                  opacity: animation,
                                  child: SlideTransition(
                                    position: Tween<Offset>(
                                      begin: const Offset(-0.012, 0),
                                      end: Offset.zero,
                                    ).animate(animation),
                                    child: child,
                                  ),
                                ),
                            child: KeyedSubtree(
                              key: ValueKey<int>(_tab),
                              child: _tab == _chatTab
                                  ? ChatTab(
                                      onOpenPlugins: _openPluginManager,
                                    )
                                  : FyBody(
                                      children: _content(
                                        context,
                                        context.read<FocusProvider>(),
                                        config,
                                        schedule,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 无边框窗口：按在栏上就能拖动整块面板。
  Widget _dragArea(Widget child) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onPanStart: (_) => windowManager.startDragging(),
    child: child,
  );

  /// 从对话页的「打开插件管理」跳到工具箱的插件管理页。
  void _openPluginManager() {
    setState(() {
      _openPluginsInToolbox = true;
      _tab = 1;
    });
  }

  Widget _compactRail(BuildContext context) {
    final c = FyColors.of(context);
    return Container(
      width: 132,
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(right: BorderSide(color: c.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
            child: _railHeader(context),
          ),
          Divider(height: 1, color: c.rule),
          const SizedBox(height: 6),
          for (var i = 0; i < _items.length; i++)
            InkWell(
              onTap: () => setState(() => _tab = i),
              child: AnimatedContainer(
                duration: Fy.d(context, Fy.row),
                curve: Fy.ease,
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: i == _tab ? c.panel2 : Colors.transparent,
                  border: Border(
                    left: BorderSide(
                      color: i == _tab ? c.accent : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _items[i].en.toUpperCase(),
                      style: FyType.mono(
                        8,
                        color: i == _tab ? c.accentInk : c.dim,
                        spacing: 0.8,
                      ),
                    ),
                    Text(
                      _items[i].zh,
                      style: FyType.text(
                        13,
                        weight: i == _tab ? 600 : 400,
                        color: i == _tab ? c.ink : c.ink2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 12, 12),
            child: Text(
              'ESC 收起',
              style: FyType.mono(9, color: c.dim),
            ),
          ),
        ],
      ),
    );
  }

  Widget _railHeader(BuildContext context) {
    final c = FyColors.of(context);
    return _dragArea(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '飞扬娘',
            style: FyType.disp(17, weight: 700, color: c.ink, height: 1.15),
          ),
          const SizedBox(height: 2),
          const FyMono('PANEL · v0.1.0', size: 9, spacing: 0.6),
        ],
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    FocusProvider focus,
    ConfigProvider config,
    ScheduleProvider schedule,
  ) => switch (_tab) {
    0 => const [ScheduleTab()],
    1 => [
      Builder(
        builder: (context) {
          final openPlugins = _openPluginsInToolbox;
          if (openPlugins) {
            // 只消费一次：之后从侧栏回到工具箱仍显示首页。
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _openPluginsInToolbox = false,
            );
          }
          return Consumer<FocusProvider>(
            builder: (_, f, __) => ToolboxPanel(
              focus: f,
              config: config,
              schedule: schedule,
              onReturnToPet: widget.onClose,
              onShowSchedule: () => setState(() => _tab = 0),
              openDropHubOnStart: widget.openDropHubOnStart,
              openPluginsOnStart: openPlugins,
            ),
          );
        },
      ),
    ],
    2 => const [SizedBox.shrink()],
    3 => [
      Consumer<FocusProvider>(
        builder: (_, f, __) => FocusTab(focus: f),
      ),
    ],
    4 => [
      Consumer<FocusProvider>(
        builder: (_, f, __) => SettingsTab(
          config: config,
          focus: f,
          autostart: widget.autostart,
          onToggleAutostart: widget.onToggleAutostart,
          onOpenGuide: () => setState(() => _tab = _guideTab),
        ),
      ),
    ],
    5 => [
      Consumer<FocusProvider>(
        builder: (_, f, __) => PetGuideTab(
          config: config,
          focus: f,
          onOpenSettings: () => setState(() => _tab = _settingsTab),
        ),
      ),
    ],
    _ => [
      Consumer<FocusProvider>(
        builder: (_, f, __) => AboutTab(config: config, focus: f),
      ),
    ],
  };
}
