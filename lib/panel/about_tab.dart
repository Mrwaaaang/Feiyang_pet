import 'package:flutter/material.dart';

import '../fy/fy.dart';
import '../mascot/mascot_config.dart';
import '../mascot/mascot_widget.dart';
import '../pet/director/pet_facts.dart';
import '../providers/config_provider.dart';
import '../providers/focus_provider.dart';
import '../update/software_update_section.dart';

/// 关于 Tab：项目简介、快捷键与仓库信息。
class AboutTab extends StatelessWidget {
  const AboutTab({super.key, required this.config, this.focus, this.now});

  final ConfigProvider config;
  final FocusProvider? focus;
  final DateTime? now;

  static const _repoUrl = 'https://github.com/gkxqh/Feiyang_pet';

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final override = focus == null
        ? null
        : PetPoseOverride.resolve(
            now: now ?? DateTime.now(),
            basePose: config.pose,
            focusPhase: focus!.phase,
            focusRunning: focus!.running,
            focusPoseOverrideEnabled: config.focusPoseOverrideEnabled,
            lateNightSleepyEnabled: config.lateNightSleepyEnabled,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FyIn(
          index: 0,
          child: FyPanel(
            accentEdge: true,
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MascotWidget.pose(
                  override != null && override.isActive
                      ? override.displayPose
                      : config.pose,
                  height: 148,
                ),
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
                        '一只蹲在你桌面角落、偶尔探头催你去上课的飞扬娘。'
                        '帮你记着下一节课和考试周、随手接住拖过来的文件，'
                        '想专心干活时还能陪你开一轮番茄钟——不打扰，但一直都在。',
                        style: FyType.text(13, color: c.dim, height: 1.6),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          const FyTag('v0.5.2'),
                          if (override != null && override.isActive)
                            FyTag(
                              '默认：${config.pose.label} · 桌宠：${override.displayPose.label}（${override.shortLabel}）',
                              tone: FyTone.warn,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const FyIn(
          index: 1,
          child: FySection(
            en: 'keys',
            cn: '快捷键',
            children: [
              FyKV('显示 / 隐藏桌宠', 'Ctrl + Alt + J'),
              FyKV('开始 / 暂停专注', 'Ctrl + Alt + O'),
              FyKV('课表切换上 / 下周', '← / →'),
              FyKV('面板收回为桌宠', 'Esc', last: true),
            ],
          ),
        ),
        const FyIn(
          index: 2,
          child: FySection(
            en: 'repository',
            cn: '仓库',
            children: [FyKV('GitHub', _repoUrl, last: true)],
          ),
        ),
        const FyIn(index: 3, child: SoftwareUpdateSection()),
      ],
    );
  }
}
