import 'package:flutter/material.dart';

import '../fy/fy.dart';
import '../mascot/mascot_assets.dart';
import '../mascot/mascot_config.dart';
import '../pet/director/pet_facts.dart';
import '../providers/config_provider.dart';
import '../providers/focus_provider.dart';
import '../schedule/academic_calendar.dart';

/// 主题分段控件的顺序：深色 / 浅色 / 跟随系统。
const _themeModes = [ThemeMode.dark, ThemeMode.light, ThemeMode.system];

/// 桌宠尺寸档位。
const _scalePresets = [0.8, 1.0, 1.2];

/// 设置 Tab：外观、人格、互动与提醒开关、校历、桌宠窗口尺寸与开机自启。
class SettingsTab extends StatelessWidget {
  const SettingsTab({
    super.key,
    required this.config,
    required this.focus,
    required this.autostart,
    required this.onToggleAutostart,
    this.onOpenGuide,
    this.now,
  });

  final ConfigProvider config;
  final FocusProvider focus;
  final bool autostart;
  final ValueChanged<bool> onToggleAutostart;
  final VoidCallback? onOpenGuide;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final themeIndex = _themeModes.indexOf(config.themeMode);
    final isSilent = config.tone == MascotTone.silent;
    final systemReducedMotion = MediaQuery.disableAnimationsOf(context);
    final poseOverride = PetPoseOverride.resolve(
      now: now ?? DateTime.now(),
      basePose: config.pose,
      focusPhase: focus.phase,
      focusRunning: focus.running,
      focusPoseOverrideEnabled: config.focusPoseOverrideEnabled,
      lateNightSleepyEnabled: config.lateNightSleepyEnabled,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FyIn(
          index: 0,
          child: FySection(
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
        ),
        FyIn(
          index: 1,
          child: FySection(
            en: 'persona',
            cn: '人格',
            children: [
              _fieldLabel(context, '台词风格'),
              const SizedBox(height: 8),
              FySegmented(
                options: [for (final t in MascotTone.values) t.label],
                current: config.tone.index,
                onChanged: (i) {
                  final next = MascotTone.values[i];
                  config.setTone(next);
                  showFyToast(
                    context,
                    next == MascotTone.silent
                        ? '已切为「关闭说话」，5 项气泡互动已暂停'
                        : '台词风格已切换为「${next.label}」',
                    tone: next == MascotTone.silent
                        ? FyTone.warn
                        : FyTone.accent,
                  );
                },
              ),
              const SizedBox(height: 6),
              PopupMenuButton<MascotPose>(
                tooltip: '选择默认姿态',
                initialValue: config.pose,
                onSelected: (next) {
                  config.setPose(next);
                  showFyToast(
                    context,
                    poseOverride.isActive
                        ? '已保存默认姿态「${next.label}」（当前仍显示${poseOverride.shortLabel}姿态）'
                        : '默认姿态已切换为「${next.label}」',
                    tone: poseOverride.isActive ? FyTone.warn : FyTone.accent,
                  );
                },
                itemBuilder: (context) {
                  final c = FyColors.of(context);
                  return [
                    if (poseOverride.isActive)
                      PopupMenuItem<MascotPose>(
                        enabled: false,
                        height: 28,
                        child: Text(
                          '当前处于${poseOverride.shortLabel}，下面改的是默认姿态',
                          style: FyType.mono(9.5, color: c.gray),
                        ),
                      ),
                    for (final pose in MascotPose.values)
                      PopupMenuItem<MascotPose>(
                        value: pose,
                        height: 34,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                pose.label,
                                style: FyType.text(
                                  13,
                                  weight: pose == config.pose ? 600 : 400,
                                  color: pose == config.pose
                                      ? c.accentInk
                                      : c.ink,
                                ),
                              ),
                            ),
                            if (pose == config.pose)
                              Icon(Icons.check, size: 15, color: c.accentInk),
                          ],
                        ),
                      ),
                  ];
                },
                child: IgnorePointer(
                  child: FyActionRow(
                    '默认姿态',
                    meta: poseOverride.isActive
                        ? '${config.pose.label} · 当前：${poseOverride.shortLabel}'
                        : config.pose.label,
                    first: true,
                    onTap: () {},
                  ),
                ),
              ),
              if (poseOverride.isActive) ...[
                const SizedBox(height: 6),
                FyNotice(poseOverride.editDefaultHint, tone: FyTone.warn),
                const SizedBox(height: 6),
              ],
              if (onOpenGuide != null)
                FyActionRow(
                  '查看互动与姿态说明',
                  meta: '10 种姿态 / 触发条件',
                  onTap: onOpenGuide,
                ),
            ],
          ),
        ),
        FyIn(
          index: 2,
          child: FySection(
            en: 'behavior',
            cn: '互动与提醒',
            children: [
              if (isSilent) ...[
                FyNotice(
                  config.silentCourseReminderEnabled
                      ? '当前为「关闭说话」，标有「已静音暂停」的项暂不触发；课前提醒已放行。'
                      : '当前为「关闭说话」，标有「已静音暂停」的项暂不触发。',
                  tone: FyTone.warn,
                ),
                const SizedBox(height: 6),
              ],
              _SwitchRow(
                label: '启动问候',
                subtitle: '打开应用时按时段或校历打招呼（节日每天一次）',
                badge: isSilent ? '已静音暂停' : null,
                enabled: !isSilent,
                value: config.bootGreetingEnabled,
                onChanged: config.setBootGreetingEnabled,
                first: true,
              ),
              _SwitchRow(
                label: '课前 15 分钟提醒',
                subtitle: '桌宠可见时，开课前高亮提醒 10 秒',
                badge: isSilent && !config.silentCourseReminderEnabled
                    ? '已静音暂停'
                    : null,
                enabled: !isSilent || config.silentCourseReminderEnabled,
                value: config.courseReminderEnabled,
                onChanged: config.setCourseReminderEnabled,
              ),
              _SwitchRow(
                label: '关闭说话时仍提醒上课',
                subtitle: '静音时依然保留课前 15 分钟提醒',
                value: config.silentCourseReminderEnabled,
                onChanged: config.setSilentCourseReminderEnabled,
              ),
              _SwitchRow(
                label: '专注与休息自动换姿',
                subtitle: '专注切「酷」、休息切「咖啡」',
                value: config.focusPoseOverrideEnabled,
                onChanged: config.setFocusPoseOverrideEnabled,
              ),
              _SwitchRow(
                label: '深夜犯困姿态',
                subtitle: '23:00–04:59 自动切为犯困姿态',
                value: config.lateNightSleepyEnabled,
                onChanged: config.setLateNightSleepyEnabled,
              ),
              _SwitchRow(
                label: '部位互动',
                subtitle: '区分摸头和戳脸的专属回应',
                badge: isSilent ? '已静音暂停' : null,
                enabled: !isSilent,
                value: config.hitZoneReactionsEnabled,
                onChanged: config.setHitZoneReactionsEnabled,
              ),
              _SwitchRow(
                label: '连戳生气反应',
                subtitle: '3 秒内连点 3 次触发生气和抖动',
                badge: isSilent ? '已静音暂停' : null,
                enabled: !isSilent,
                value: config.rapidTapAngryEnabled,
                onChanged: config.setRapidTapAngryEnabled,
              ),
              _SwitchRow(
                label: '拖动惊讶反馈',
                subtitle: '拖动窗口时切惊讶表情并弹气泡',
                badge: isSilent ? '已静音暂停' : null,
                enabled: !isSilent,
                value: config.dragReactionEnabled,
                onChanged: config.setDragReactionEnabled,
              ),
              _SwitchRow(
                label: '呼吸与微动效',
                subtitle: systemReducedMotion
                    ? '系统已开启「减少动态效果」，当前动效已暂停。'
                    : '总开关，控制上下浮动及各类微动效',
                badge: systemReducedMotion ? '系统已减弱' : null,
                badgeTone: FyTone.warn,
                value: config.petAnimationsEnabled,
                onChanged: config.setPetAnimationsEnabled,
              ),
              _SwitchRow(
                label: '上下浮动',
                subtitle: systemReducedMotion
                    ? '系统已开启「减少动态效果」，当前动效已暂停。'
                    : !config.petAnimationsEnabled
                    ? '已随总开关暂停。'
                    : '待机时的持续上下浮动（关闭后保留微动效）',
                badge: systemReducedMotion
                    ? '系统已减弱'
                    : !config.petAnimationsEnabled
                    ? '随总开关关闭'
                    : null,
                badgeTone: systemReducedMotion ? FyTone.warn : FyTone.neutral,
                enabled: config.petAnimationsEnabled,
                value: config.petFloatingEnabled,
                onChanged: config.setPetFloatingEnabled,
              ),
            ],
          ),
        ),
        FyIn(
          index: 3,
          child: FySection(
            en: 'calendar',
            cn: '校历',
            children: [
              _fieldLabel(context, '事件倒计时'),
              const SizedBox(height: 8),
              FySegmented(
                options: [
                  for (final m in CalendarCountdownMode.values) m.label,
                ],
                current: config.countdownMode.index,
                onChanged: (i) =>
                    config.setCountdownMode(CalendarCountdownMode.values[i]),
              ),
              const SizedBox(height: 6),
              FyMono(
                '只控制课表顶栏的倒计时，不影响启动时的节日和考试周问候',
                size: 11,
                color: FyColors.of(context).dim,
              ),
            ],
          ),
        ),
        FyIn(
          index: 4,
          child: FySection(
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
                label: '双击打开面板',
                subtitle: '双击桌宠打开完整面板',
                value: config.doubleTapPanelEnabled,
                onChanged: config.setDoubleTapPanelEnabled,
              ),
              _SwitchRow(
                label: '开机自启',
                value: autostart,
                onChanged: onToggleAutostart,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _fieldLabel(BuildContext context, String text) =>
      FyMono(text, size: 11, color: FyColors.of(context).gray);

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
}

/// 设置行：标签 + 可选徽标/说明 + 开关（支持静音等场景的置灰禁用态）。
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.badge,
    this.badgeTone = FyTone.neutral,
    this.enabled = true,
    this.first = false,
  });

  final String label;
  final String? subtitle;
  final String? badge;
  final FyTone badgeTone;
  final bool enabled;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Semantics(
      enabled: enabled,
      child: IgnorePointer(
        ignoring: !enabled,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.5,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            decoration: BoxDecoration(
              border: first ? null : Border(top: BorderSide(color: c.rule)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            label,
                            style: FyType.text(14, weight: 500, color: c.ink2),
                          ),
                          if (badge != null) FyTag(badge!, tone: badgeTone),
                        ],
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: FyType.text(12, color: c.dim, height: 1.4),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FySwitch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
