import 'package:flutter/material.dart';

import '../fy/fy.dart';
import '../mascot/mascot_assets.dart';
import '../mascot/mascot_config.dart';
import '../providers/config_provider.dart';
import '../schedule/academic_calendar.dart';

/// 主题分段控件的顺序：深色 / 浅色 / 跟随系统。
const _themeModes = [ThemeMode.dark, ThemeMode.light, ThemeMode.system];

/// 桌宠尺寸档位。
const _scalePresets = [0.8, 1.0, 1.2];

/// 设置 Tab：外观、人格、桌宠窗口尺寸与开机自启。
class SettingsTab extends StatelessWidget {
  const SettingsTab({
    super.key,
    required this.config,
    required this.autostart,
    required this.onToggleAutostart,
  });

  final ConfigProvider config;
  final bool autostart;
  final ValueChanged<bool> onToggleAutostart;

  @override
  Widget build(BuildContext context) {
    final themeIndex = _themeModes.indexOf(config.themeMode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                config.setPose(values[(config.pose.index + 1) % values.length]);
              },
            ),
          ],
        ),
        FySection(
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
              value: autostart,
              onChanged: onToggleAutostart,
            ),
          ],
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
