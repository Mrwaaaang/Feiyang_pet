import 'package:flutter/material.dart';

import '../fy/fy.dart';
import '../providers/focus_provider.dart';

/// 专注 Tab：倒计时主卡、今日统计与时长分段选择。
class FocusTab extends StatelessWidget {
  const FocusTab({super.key, required this.focus});

  final FocusProvider focus;

  @override
  Widget build(BuildContext context) {
    const presets = FocusProvider.presets;
    final current = presets.indexOf(focus.focusMinutes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FyIn(child: _TimerCard(focus: focus)),
        const SizedBox(height: 14),
        FyIn(
          index: 1,
          child: Row(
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
        ),
        const SizedBox(height: 18),
        FyIn(
          index: 2,
          child: FySection(
            en: 'duration',
            cn: '专注时长',
            trailing: focus.active ? const FyTag('计时中锁定') : null,
            children: [
              Semantics(
                enabled: !focus.active,
                child: IgnorePointer(
                  ignoring: focus.active,
                  child: Opacity(
                    opacity: focus.active ? 0.45 : 1.0,
                    child: FySegmented(
                      options: [for (final m in presets) '$m 分'],
                      current: current < 0 ? 0 : current,
                      onChanged: (i) => focus.setFocusMinutes(presets[i]),
                    ),
                  ),
                ),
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
        ),
      ],
    );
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
    final total =
        (focus.phase == FocusPhase.focus
            ? focus.focusMinutes
            : focus.restMinutes) *
        60;
    final progress = !active || total <= 0
        ? 0.0
        : ((total - focus.remaining) / total).clamp(0.0, 1.0);
    // 待机时显示所选时长的预览，倒计时只在计时中变化
    final clock = active ? focus.clock : _mmss(focus.focusMinutes * 60);
    return FyPanel(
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
  const _StatCard({required this.value, required this.en, required this.cn});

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
