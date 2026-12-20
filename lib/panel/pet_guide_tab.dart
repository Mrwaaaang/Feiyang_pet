import 'package:flutter/material.dart';

import '../fy/fy.dart';
import '../mascot/mascot_assets.dart';
import '../mascot/mascot_config.dart';
import '../mascot/mascot_widget.dart';
import '../pet/director/pet_facts.dart';
import '../providers/config_provider.dart';
import '../providers/focus_provider.dart';

class _PoseGuideItem {
  const _PoseGuideItem({
    required this.pose,
    required this.summary,
    this.badge,
  });

  final MascotPose pose;
  final String summary;
  final String? badge;
}

class _TriggerGuideItem {
  const _TriggerGuideItem({
    required this.title,
    required this.condition,
    required this.effect,
    this.badge,
    this.settingHint,
    this.highlight = false,
  });

  final String title;
  final String condition;
  final String effect;
  final String? badge;
  final String? settingHint;
  final bool highlight;
}

/// 面向用户的互动与姿态说明页：解释当前姿态优先级、10 种姿态出现原因与触发条件。
class PetGuideTab extends StatelessWidget {
  const PetGuideTab({
    super.key,
    required this.config,
    required this.focus,
    this.onOpenSettings,
    this.now,
  });

  final ConfigProvider config;
  final FocusProvider focus;
  final VoidCallback? onOpenSettings;
  final DateTime? now;

  static const _poses = <_PoseGuideItem>[
    _PoseGuideItem(
      pose: MascotPose.stand,
      summary: '平时的默认待机姿态；手动结束一轮专注，或关闭「深夜犯困姿态」后的深夜开场问候时也会切到这里。',
      badge: '默认可选',
    ),
    _PoseGuideItem(
      pose: MascotPose.smile,
      summary: '摸头（含考试周深夜彩蛋）以及午间（11:00–13:59）开场问候时出现。',
      badge: '日常高频',
    ),
    _PoseGuideItem(
      pose: MascotPose.thumbsup,
      summary: '专注刚结束夸奖你时（前 3 秒）、文件暂存成功（高亮 8 秒），或闲聊提到加油、厉害、努力、奖励时出现。',
      badge: '鼓励反馈',
    ),
    _PoseGuideItem(
      pose: MascotPose.salute,
      summary: '开课前 15 分钟提醒（高亮 10 秒）、早上（05:00–10:59）开场问候，或考试周启动祝福时出现。',
      badge: '提醒/晨间',
    ),
    _PoseGuideItem(
      pose: MascotPose.cool,
      summary: '专注计时中常驻（默认不能手动换姿）、开始专注时，或高冷风格下的日常闲聊。',
      badge: '专注常驻',
    ),
    _PoseGuideItem(
      pose: MascotPose.lively,
      summary: '节日开场问候、下午（14:00–17:59）开场问候，或休息时间结束提醒起身活动时出现。',
      badge: '问候/提醒',
    ),
    _PoseGuideItem(
      pose: MascotPose.coffee,
      summary: '休息时常驻（默认不能手动换姿）、专注结束提醒喝水时（4 秒）、深夜（23:00–04:59）犯困与问候，或闲聊提到咖啡、喝水、睡觉、熬夜时出现。',
      badge: '休息/深夜',
    ),
    _PoseGuideItem(
      pose: MascotPose.wink,
      summary: '戳脸蛋、晚间（18:00–22:59）开场问候，或元气/混合风格下的日常闲聊。',
      badge: '互动/晚间',
    ),
    _PoseGuideItem(
      pose: MascotPose.angry,
      summary: '3 秒内连续点击飞扬娘达到 3 次时触发（附带左右抖动），或闲聊提到别戳/砸键盘/抖腿时出现。',
      badge: '可关闭',
    ),
    _PoseGuideItem(
      pose: MascotPose.shocked,
      summary: '拖动窗口移动位置、把文件拖到她身上悬停时，或闲聊提到保存/报错/罢工时出现。',
      badge: '可关闭',
    ),
  ];

  static const _triggers = <_TriggerGuideItem>[
    _TriggerGuideItem(
      title: '启动问候与校历祝福',
      badge: '每日一次（节日）',
      condition: '打开应用时自动判断当前时段（早 5–11 点、午 11–14 点、下午 14–18 点、晚 18–23 点、深夜 23–5 点）以及内置校历节日/考试周。',
      effect: '节日或考试周当天只问候一次（重启也不会重复），再打开时改为按时段打招呼，停留 5–6 秒。',
      settingHint: '设置 → 互动与提醒 → 启动问候',
    ),
    _TriggerGuideItem(
      title: '摸头 / 戳脸 / 随机闲聊',
      badge: '分区互动',
      condition: '点头部附近（约上部 28%）是摸头，脸部（约 28%–52%）是戳脸，其余位置是随机闲聊；摸头和戳脸各有 3 秒间隔。',
      effect: '摸头会开心点头，戳脸会眨眼轻跳；考试周深夜摸头有专属彩蛋（间隔 20 秒）。间隔内再点会随机闲聊，停留 4 秒。',
      settingHint: '设置 → 互动与提醒 → 部位互动',
    ),
    _TriggerGuideItem(
      title: '连戳生气',
      badge: '可关闭',
      condition: '3 秒内连点 3 次（快速连点不会误触双击开面板）；生气后会重新计数，停顿后再摸头恢复正常反应。',
      effect: '切生气表情并左右抖动 4 秒；生气后 6 秒内继续猛点，会简短回应 2 秒。',
      settingHint: '设置 → 互动与提醒 → 连戳生气反应',
    ),
    _TriggerGuideItem(
      title: '拖动与快捷操作',
      badge: '可关闭惊讶',
      condition: '按住拖动可移动桌宠位置（停下 0.5 秒自动保存）；双击打开完整面板（可在设置关闭；开启连戳生气且非静音时，会短暂等待约 0.3 秒以确认不是连戳）；右键或长按打开 8 行菜单。',
      effect: '拖动开始会切换惊讶表情并弹气泡（间隔 4 秒）。',
      settingHint: '设置 → 互动与提醒 → 拖动惊讶反馈',
    ),
    _TriggerGuideItem(
      title: '拖入文件（中转站）',
      badge: '重要提醒',
      highlight: true,
      condition: '将文件拖到飞扬娘身上悬停或松手暂存（仅在非面板态生效）。',
      effect: '悬停时惊讶并自动展开侧边抽屉，移开且暂存为空时 0.3 秒后收起；暂存完成后点赞并高亮提示 8 秒。即使开启「关闭说话」也会显示。',
    ),
    _TriggerGuideItem(
      title: '专注与休息联动',
      badge: '两段衔接',
      condition: '开始专注、本轮专注完成、休息结束或手动结束本轮。',
      effect: '开始时切「酷」并点头；跑完一轮先点赞夸 3 秒，再切端咖啡提醒休息 4 秒；休息结束挥手 5 秒；手动结束回到「站立」。专注和休息期间默认不能手动换姿。',
      settingHint: '设置 → 互动与提醒 → 专注与休息自动换姿',
    ),
    _TriggerGuideItem(
      title: '课前 15 分钟提醒',
      badge: '重要提醒',
      highlight: true,
      condition: '每分钟检查一次；仅在桌宠或抽屉态、窗口未隐藏时生效（默认「关闭说话」时暂停，可在设置开启放行）。',
      effect: '开课前 15 分钟内敬礼并高亮提示 10 秒，同一节课只提醒一次，不会被普通点击顶掉。',
      settingHint: '设置 → 互动与提醒 → 课前 15 分钟提醒',
    ),
    _TriggerGuideItem(
      title: '深夜犯困态',
      badge: '环境状态',
      condition: '本机时间位于 23:00–04:59，且未进入专注/休息或拖入文件悬停。',
      effect: '平时自动停留在端咖啡的犯困姿态（右键暂不可手动换姿）；播完临时互动气泡后仍会回到该状态。',
      settingHint: '设置 → 互动与提醒 → 深夜犯困姿态',
    ),
  ];

  int _disabledSwitchCount() {
    var count = 0;
    if (!config.bootGreetingEnabled) count++;
    if (!config.courseReminderEnabled) count++;
    if (!config.focusPoseOverrideEnabled) count++;
    if (!config.lateNightSleepyEnabled) count++;
    if (!config.hitZoneReactionsEnabled) count++;
    if (!config.rapidTapAngryEnabled) count++;
    if (!config.dragReactionEnabled) count++;
    if (!config.petAnimationsEnabled) count++;
    if (!config.petFloatingEnabled) count++;
    if (!config.doubleTapPanelEnabled) count++;
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final disabledCount = _disabledSwitchCount();
    final systemReducedMotion = MediaQuery.disableAnimationsOf(context);
    final isSilent = config.tone == MascotTone.silent;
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
        FyPanel(
          cut: true,
          accentEdge: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FyEyebrow('interaction guide', slash: true),
              const SizedBox(height: 6),
              Text(
                '飞扬娘什么时候会换姿势、说话？',
                style: FyType.disp(20, weight: 700, color: c.ink, height: 1.25),
              ),
              const SizedBox(height: 8),
              Text(
                '她的姿势按下面顺序从左到右生效：临时反应播完会自动退回上一级，'
                '不会改掉你在菜单或设置里选好的默认姿态。',
                style: FyType.text(13, color: c.dim, height: 1.6),
              ),
              const SizedBox(height: 14),
              const Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FyTag('1 临时反应（点击/提醒）', tone: FyTone.accent),
                  _FlowArrow(),
                  FyTag('2 专注 / 休息 / 拖入文件'),
                  _FlowArrow(),
                  FyTag('3 深夜犯困'),
                  _FlowArrow(),
                  FyTag('4 你选的默认姿态'),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: c.panel2,
                  border: Border.all(color: c.rule),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        FyMono('当前状态', size: 10, color: c.accentInk),
                        const Spacer(),
                        if (isSilent)
                          const FyTag('关闭说话', tone: FyTone.warn),
                        if (systemReducedMotion) ...[
                          const SizedBox(width: 6),
                          const FyTag('系统已减弱动效', tone: FyTone.warn),
                        ],
                        if (disabledCount > 0) ...[
                          const SizedBox(width: 6),
                          FyTag('已关 $disabledCount 项开关'),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      poseOverride.statusText,
                      style: FyType.text(13, weight: 500, color: c.ink),
                    ),
                    if (isSilent) ...[
                      const SizedBox(height: 4),
                      Text(
                        config.silentCourseReminderEnabled
                            ? '当前为「关闭说话」：问候、部位互动、连戳生气和拖动惊讶已暂停；文件拖放、抽屉操作与课前 15 分钟提醒仍会提示。'
                            : '当前为「关闭说话」：问候、课前提醒、部位互动、连戳生气、拖动惊讶和换姿提示已暂停；文件拖放与抽屉操作仍会提示。',
                        style: FyType.text(12, color: c.dim, height: 1.45),
                      ),
                    ],
                    if (systemReducedMotion) ...[
                      const SizedBox(height: 4),
                      Text(
                        '系统已开启「减少动态效果」，桌宠和面板里的角色动画已自动暂停。',
                        style: FyType.text(12, color: c.dim, height: 1.45),
                      ),
                    ],
                  ],
                ),
              ),
              if (onOpenSettings != null) ...[
                const SizedBox(height: 10),
                FyActionRow(
                  '去设置里开关不需要的功能',
                  meta: '互动与提醒',
                  first: true,
                  onTap: onOpenSettings,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        FySection(
          en: 'poses',
          cn: '10 种姿态出现原因',
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 12.0;
                final twoCols = constraints.maxWidth >= 560;
                final itemWidth = twoCols
                    ? (constraints.maxWidth - gap) / 2
                    : constraints.maxWidth;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final item in _poses)
                      SizedBox(
                        width: itemWidth,
                        child: _PoseCard(item: item),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
        FySection(
          en: 'triggers',
          cn: '触发条件与频次',
          children: [
            for (var i = 0; i < _triggers.length; i++)
              _TriggerRow(
                item: _triggers[i],
                last: i == _triggers.length - 1,
              ),
          ],
        ),
        const FySection(
          en: 'rules',
          cn: '常见问题：为什么没反应或被拦住了？',
          children: [
            FyKV(
              '单击顶不掉上课/文件提醒',
              '重要提醒（上课、文件暂存）和启动问候、专注切换的优先级更高，显示期间单击闲聊不会顶掉它们',
            ),
            FyKV(
              '「关闭说话」还会有提示吗？',
              '启动问候、课前提醒、部位互动、连戳生气、拖动惊讶和换姿提示都会暂停；拖入文件、中转站操作和刚切到「关闭说话」时的确认提示仍会显示',
            ),
            FyKV(
              '专注、休息或深夜犯困时换不了姿势',
              '专注、休息（含暂停）或深夜（23:00–04:59）期间右键不能直接换姿；在设置或工具箱里改的是平时默认姿态，等状态结束或关掉对应开关后生效',
            ),
            FyKV(
              '角色完全静止不动了',
              '检查「设置 → 互动与提醒」里的「呼吸与微动效」和「上下浮动」，也确认 Windows 是否开启了「减少动态效果」（本页的姿态预览本身不上下浮动）',
              last: true,
            ),
          ],
        ),
      ],
    );
  }
}

class _FlowArrow extends StatelessWidget {
  const _FlowArrow();

  @override
  Widget build(BuildContext context) =>
      Icon(Icons.chevron_right, size: 14, color: FyColors.of(context).dim);
}

class _PoseCard extends StatelessWidget {
  const _PoseCard({required this.item});

  final _PoseGuideItem item;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPanel(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 62,
            height: 76,
            color: c.panel2,
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.contain,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: MascotWidget.pose(
                  item.pose,
                  height: 70,
                  floating: false,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      item.pose.label,
                      style: FyType.text(14, weight: 700, color: c.ink),
                    ),
                    const Spacer(),
                    if (item.badge != null) FyTag(item.badge!),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  item.summary,
                  style: FyType.text(12.5, color: c.dim, height: 1.45),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TriggerRow extends StatelessWidget {
  const _TriggerRow({required this.item, required this.last});

  final _TriggerGuideItem item;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: c.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                item.title,
                style: FyType.text(14, weight: 700, color: c.ink),
              ),
              const SizedBox(width: 8),
              if (item.badge != null)
                FyTag(
                  item.badge!,
                  tone: item.highlight ? FyTone.accent : FyTone.neutral,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '触发：${item.condition}',
            style: FyType.text(12.5, color: c.ink2, height: 1.5),
          ),
          const SizedBox(height: 2),
          Text(
            '表现：${item.effect}',
            style: FyType.text(12.5, color: c.dim, height: 1.5),
          ),
          if (item.settingHint != null) ...[
            const SizedBox(height: 4),
            FyMono(item.settingHint!, size: 10, color: c.gray),
          ],
        ],
      ),
    );
  }
}
