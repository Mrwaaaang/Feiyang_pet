import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../fy/fy.dart';
import '../plugins/plugin_registry.dart';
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

/// 面板侧栏的一个目的地。使用稳定的字符串 id，避免插件扩展 Tab 时
/// 让内置 Tab 的数字索引发生漂移。
class _PanelTab {
  const _PanelTab({required this.id, required this.en, required this.zh});

  final String id;
  final String en;
  final String zh;
}

/// 面板：把桌宠窗原地放大成一块工作面板（单窗口多形态）。
///
/// 与桌宠共用同一棵 Provider 树，所以专注状态、配置、课表都是直接读的，
/// 不需要跨窗口同步。内置 Tab 固定；插件能力（如 `capabilities: ["chat"]`）
/// 在宿主侧注册为附加 Tab，仅当存在已启用且可加载的对应插件时显示。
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

  /// 内置 Tab 的起始索引（0 课表 / 1 工具箱 / 2 专注 / 3 设置 / 4 互动说明 / 5 关于）。
  final int initialTab;
  final bool openDropHubOnStart;

  @override
  State<PanelView> createState() => _PanelViewState();
}

class _PanelViewState extends State<PanelView> {
  static const _scheduleTab = _PanelTab(
    id: 'schedule',
    en: 'schedule',
    zh: '课表',
  );
  static const _toolboxTab = _PanelTab(
    id: 'toolbox',
    en: 'toolbox',
    zh: '工具箱',
  );
  static const _chatTab = _PanelTab(id: 'chat', en: 'chat', zh: '对话');
  static const _focusTab = _PanelTab(id: 'focus', en: 'focus', zh: '专注');
  static const _settingsTab = _PanelTab(
    id: 'settings',
    en: 'settings',
    zh: '设置',
  );
  static const _guideTab = _PanelTab(id: 'guide', en: 'guide', zh: '互动说明');
  static const _aboutTab = _PanelTab(id: 'about', en: 'about', zh: '关于');
  static const _builtInTabs = [
    _scheduleTab,
    _toolboxTab,
    _focusTab,
    _settingsTab,
    _guideTab,
    _aboutTab,
  ];

  late String _tabId = _tabIdForInitial(widget.initialTab);
  Timer? _scheduleClockTimer;
  bool _openPluginsInToolbox = false;

  static String _tabIdForInitial(int index) {
    if (index < 0 || index >= _builtInTabs.length) return _scheduleTab.id;
    return _builtInTabs[index].id;
  }

  /// 已启用、可加载且声明了 `chat` 能力的插件存在时，才向侧栏贡献「对话」Tab。
  static List<_PanelTab> _visibleTabs(PluginService plugins) {
    return [
      _scheduleTab,
      _toolboxTab,
      if (plugins.hasEnabledCapability('chat')) _chatTab,
      ..._builtInTabs.skip(2),
    ];
  }

  @override
  void initState() {
    super.initState();
    _scheduleClockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && _tabId != _focusTab.id) setState(() {});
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
    if (_tabId != _scheduleTab.id || _isEditingText) return;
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
    final plugins = context.watch<PluginService>();
    final tabs = _visibleTabs(plugins);
    final activeId = tabs.any((tab) => tab.id == _tabId)
        ? _tabId
        : _scheduleTab.id;
    if (activeId != _tabId) {
      // 当前 Tab 因插件停用/卸载而消失：下一帧回到课表，避免在 build 中 setState。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _tabId != activeId) {
          setState(() => _tabId = activeId);
        }
      });
    }
    final currentTab = tabs.firstWhere(
      (tab) => tab.id == activeId,
      orElse: () => _scheduleTab,
    );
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
                  _compactRail(context, tabs, activeId),
                  Expanded(
                    child: Column(
                      children: [
                        _dragArea(
                          FyTopBar(
                            en: currentTab.en,
                            title: currentTab.zh,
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
                              key: ValueKey<String>(activeId),
                              child: activeId == _chatTab.id
                                  ? ChatTab(onOpenPlugins: _openPluginManager)
                                  : FyBody(
                                      children: _content(
                                        context,
                                        activeId,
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
      _tabId = _toolboxTab.id;
    });
  }

  Widget _compactRail(
    BuildContext context,
    List<_PanelTab> tabs,
    String activeId,
  ) {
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
          for (final tab in tabs)
            InkWell(
              onTap: () => setState(() => _tabId = tab.id),
              child: AnimatedContainer(
                duration: Fy.d(context, Fy.row),
                curve: Fy.ease,
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: tab.id == activeId ? c.panel2 : Colors.transparent,
                  border: Border(
                    left: BorderSide(
                      color: tab.id == activeId ? c.accent : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tab.en.toUpperCase(),
                      style: FyType.mono(
                        8,
                        color: tab.id == activeId ? c.accentInk : c.dim,
                        spacing: 0.8,
                      ),
                    ),
                    Text(
                      tab.zh,
                      style: FyType.text(
                        13,
                        weight: tab.id == activeId ? 600 : 400,
                        color: tab.id == activeId ? c.ink : c.ink2,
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
    String tabId,
    FocusProvider focus,
    ConfigProvider config,
    ScheduleProvider schedule,
  ) => switch (tabId) {
    'schedule' => const [ScheduleTab()],
    'toolbox' => [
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
              onShowSchedule: () => setState(() => _tabId = _scheduleTab.id),
              openDropHubOnStart: widget.openDropHubOnStart,
              openPluginsOnStart: openPlugins,
            ),
          );
        },
      ),
    ],
    'focus' => [
      Consumer<FocusProvider>(
        builder: (_, f, __) => FocusTab(focus: f),
      ),
    ],
    'settings' => [
      Consumer<FocusProvider>(
        builder: (_, f, __) => SettingsTab(
          config: config,
          focus: f,
          autostart: widget.autostart,
          onToggleAutostart: widget.onToggleAutostart,
          onOpenGuide: () => setState(() => _tabId = _guideTab.id),
        ),
      ),
    ],
    'guide' => [
      Consumer<FocusProvider>(
        builder: (_, f, __) => PetGuideTab(
          config: config,
          focus: f,
          onOpenSettings: () => setState(() => _tabId = _settingsTab.id),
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
