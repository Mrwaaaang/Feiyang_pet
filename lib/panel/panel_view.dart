import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../fy/fy.dart';
import '../mascot/mascot_assets.dart';
import '../mascot/mascot_config.dart';
import '../mascot/mascot_widget.dart';
import '../providers/config_provider.dart';
import '../providers/focus_provider.dart';

/// 主题分段控件的顺序：深色 / 浅色 / 跟随系统。
const _themeModes = [ThemeMode.dark, ThemeMode.light, ThemeMode.system];

/// 桌宠尺寸档位。
const _scalePresets = [0.8, 1.0, 1.2];

/// 面板：把桌宠窗原地放大成一块工作面板（单窗口双形态）。
///
/// 与桌宠共用同一棵 Provider 树，所以专注状态、配置都是直接读的，
/// 不需要跨窗口同步。
class PanelView extends StatefulWidget {
  const PanelView({
    super.key,
    required this.autostart,
    required this.onToggleAutostart,
    required this.onClose,
  });

  final bool autostart;
  final ValueChanged<bool> onToggleAutostart;

  /// 收回成桌宠。
  final VoidCallback onClose;

  @override
  State<PanelView> createState() => _PanelViewState();
}

class _PanelViewState extends State<PanelView> {
  static const _items = [
    FyTabItem(en: 'focus', zh: '专注'),
    FyTabItem(en: 'settings', zh: '设置'),
    FyTabItem(en: 'about', zh: '关于'),
  ];

  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final focus = context.watch<FocusProvider>();
    final config = context.watch<ConfigProvider>();
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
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
                  FyRail(
                    items: _items,
                    current: _tab,
                    onTap: (i) => setState(() => _tab = i),
                    header: _railHeader(context),
                  ),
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
                              FyTag(
                                focus.active ? '计时中' : '待机',
                                tone: focus.active
                                    ? FyTone.accent
                                    : FyTone.neutral,
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: FyBody(
                            children: _content(context, focus, config),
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

  Widget _railHeader(BuildContext context) {
    final c = FyColors.of(context);
    return _dragArea(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FyEyebrow('feiyang pet', slash: true),
          const SizedBox(height: 6),
          Text(
            '飞扬娘',
            style: FyType.disp(21, weight: 700, color: c.ink, height: 1.15),
          ),
          const SizedBox(height: 2),
          const FyMono('PANEL · v0.1.0', size: 10, spacing: 1),
        ],
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    FocusProvider focus,
    ConfigProvider config,
  ) => switch (_tab) {
    0 => _focus(context, focus),
    1 => _settings(context, config),
    _ => _about(context, config),
  };

  // ── 专注 ──

  List<Widget> _focus(BuildContext context, FocusProvider focus) {
    const presets = FocusProvider.presets;
    final current = presets.indexOf(focus.focusMinutes);
    return [
      FyIn(child: _TimerCard(focus: focus)),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: _StatCard(
              value: '${focus.rounds}',
              en: 'ROUNDS',
              cn: '今日轮数',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _StatCard(
              value: '${focus.todayMinutes}',
              en: 'MINUTES',
              cn: '今日专注',
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      FySection(
        en: 'duration',
        cn: '专注时长',
        children: [
          FySegmented(
            options: [for (final m in presets) '$m 分'],
            current: current < 0 ? 0 : current,
            onChanged: focus.active
                ? (_) {}
                : (i) => focus.setFocusMinutes(presets[i]),
          ),
          const SizedBox(height: 10),
          FyMono(
            focus.active
                ? '计时中不能改时长，先结束本轮。'
                : '计时结束自动进入 ${focus.restMinutes} 分钟休息。',
            size: 11,
          ),
        ],
      ),
    ];
  }

  // ── 设置 ──

  List<Widget> _settings(BuildContext context, ConfigProvider config) {
    final themeIndex = _themeModes.indexOf(config.themeMode);
    return [
      FySection(
        en: 'appearance',
        cn: '外观',
        first: true,
        children: [
          _fieldLabel(context, '主题'),
          const SizedBox(height: 8),
          FySegmented(
            options: const ['深色', '浅色', '跟随系统'],
            current: themeIndex < 0 ? 0 : themeIndex,
            onChanged: (i) => config.setThemeMode(_themeModes[i]),
          ),
        ],
      ),
      FySection(
        en: 'persona',
        cn: '人格',
        children: [
          _fieldLabel(context, '台词风格'),
          const SizedBox(height: 8),
          FySegmented(
            options: [for (final t in MascotTone.values) t.label],
            current: config.tone.index,
            onChanged: (i) => config.setTone(MascotTone.values[i]),
          ),
          const SizedBox(height: 6),
          FyActionRow(
            '当前姿态',
            meta: config.pose.label,
            first: true,
            onTap: () {
              final values = MascotPose.values;
              config.setPose(
                values[(config.pose.index + 1) % values.length],
              );
            },
          ),
        ],
      ),
      FySection(
        en: 'window',
        cn: '桌宠窗口',
        children: [
          _fieldLabel(context, '尺寸'),
          const SizedBox(height: 8),
          FySegmented(
            options: const ['小', '中', '大'],
            current: _nearestScale(config.scale),
            onChanged: (i) => config.setScale(_scalePresets[i]),
          ),
          const SizedBox(height: 6),
          _SwitchRow(
            label: '开机自启',
            value: widget.autostart,
            onChanged: widget.onToggleAutostart,
          ),
        ],
      ),
    ];
  }

  Widget _fieldLabel(BuildContext context, String text) => FyMono(
    text,
    size: 11,
    color: FyColors.of(context).gray,
  );

  int _nearestScale(double scale) {
    var best = 0;
    var gap = double.infinity;
    for (var i = 0; i < _scalePresets.length; i++) {
      final d = (_scalePresets[i] - scale).abs();
      if (d < gap) {
        gap = d;
        best = i;
      }
    }
    return best;
  }

  // ── 关于 ──

  List<Widget> _about(BuildContext context, ConfigProvider config) {
    final c = FyColors.of(context);
    return [
      FyPanel(
        cut: true,
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MascotWidget.pose(config.pose, height: 148),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FyEyebrow('desktop companion', slash: true),
                  const SizedBox(height: 6),
                  Text(
                    '飞扬娘 · 桌面助手',
                    style: FyType.disp(
                      21,
                      weight: 700,
                      color: c.ink,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '住在桌面角落的一只飞扬娘：专注计时、课表提醒、工具箱。'
                    '与云上飞扬的业务和大修系统无关，只借用形象。',
                    style: FyType.text(13, color: c.dim, height: 1.6),
                  ),
                  const SizedBox(height: 12),
                  const Row(
                    children: [
                      FyTag('v0.1.0'),
                      SizedBox(width: 6),
                      FyTag('STAGE 4'),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      const FySection(
        en: 'keys',
        cn: '快捷键',
        children: [
          FyKV('显示 / 隐藏桌宠', 'Ctrl + Alt + J'),
          FyKV('开始 / 暂停专注', 'Ctrl + Alt + O', last: true),
        ],
      ),
      const FySection(
        en: 'next',
        cn: '接下来',
        children: [
          FyKV('课表 · 粘贴导入', '阶段 5'),
          FyKV('课表 · 在线拉取', '阶段 6'),
          FyKV('工具箱', '阶段 7', last: true),
        ],
      ),
      const SizedBox(height: 16),
      const FyMono('AGPL-3.0 · 课表解析将移植自 Bugaoshan', size: 10),
    ];
  }
}

/// 秒数转 mm:ss。
String _mmss(int total) {
  final m = (total ~/ 60).toString().padLeft(2, '0');
  final s = (total % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// 倒计时主卡：阶段、剩余时间、进度、主操作。
class _TimerCard extends StatelessWidget {
  const _TimerCard({required this.focus});

  final FocusProvider focus;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final active = focus.active;
    final running = focus.running;
    final total = (focus.phase == FocusPhase.focus
            ? focus.focusMinutes
            : focus.restMinutes) *
        60;
    final progress = !active || total <= 0
        ? 0.0
        : ((total - focus.remaining) / total).clamp(0.0, 1.0);
    // 待机时显示所选时长的预览，倒计时只在计时中变化
    final clock = active
        ? focus.clock
        : _mmss(focus.focusMinutes * 60);
    return FyPanel(
      cut: true,
      accentEdge: active,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const FyEyebrow('timer', slash: true),
              const SizedBox(width: 10),
              FyTag(
                focus.phaseLabel,
                tone: active ? FyTone.accent : FyTone.neutral,
              ),
              const Spacer(),
              FyMono(
                running
                    ? 'RUNNING'
                    : active
                    ? 'PAUSED'
                    : 'READY',
                spacing: 1,
                color: running ? c.accentInk : c.dim,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(clock, style: FyType.stat(c.ink, size: 56)),
              const SizedBox(width: 10),
              const Padding(
                padding: EdgeInsets.only(bottom: 9),
                child: FyMono('MM:SS', size: 10, spacing: 1),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FyProgress(value: progress),
          const SizedBox(height: 16),
          Row(
            children: [
              FyButton(
                active ? (running ? '暂停' : '继续') : '开始专注',
                onPressed: () => active ? focus.toggle() : focus.start(),
              ),
              if (active) ...[
                const SizedBox(width: 10),
                FyButton(
                  '结束本轮',
                  kind: FyButtonKind.ghost,
                  onPressed: focus.stop,
                ),
              ],
              const Spacer(),
              FyMono(
                '专注 ${focus.focusMinutes} 分 / 休息 ${focus.restMinutes} 分',
                size: 11,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 统计卡：一个大数字加中英文说明。
class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.value,
    required this.en,
    required this.cn,
  });

  final String value;
  final String en;
  final String cn;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPanel(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Row(
        children: [
          FySettle(value, style: FyType.stat(c.ink, size: 28)),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FyMono(en, size: 9, spacing: 1),
              Text(cn, style: FyType.text(12, color: c.dim, height: 1.3)),
            ],
          ),
        ],
      ),
    );
  }
}

/// 设置行：标签 + 开关。
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.rule)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: FyType.text(14, weight: 500, color: c.ink2),
            ),
          ),
          FySwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
