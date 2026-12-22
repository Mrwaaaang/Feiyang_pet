import 'package:flutter/material.dart';

import '../fy/fy.dart';
import '../mascot/mascot_assets.dart';
import '../mascot/mascot_config.dart';
import '../mascot/mascot_widget.dart';
import '../pet/director/pet_facts.dart';
import '../providers/config_provider.dart';
import '../providers/focus_provider.dart';

class _PoseGuideItem {
  const _PoseGuideItem({required this.pose, required this.summary, this.badge});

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
      summary: '默认待机姿态，手动结束专注时也会回到这里。',
      badge: '默认可选',
    ),
    _PoseGuideItem(
      pose: MascotPose.smile,
      summary: '摸头（含考试周深夜彩蛋）或午间问候时出现。',
      badge: '日常高频',
    ),
    _PoseGuideItem(
      pose: MascotPose.thumbsup,
      summary: '专注结束夸奖（3 秒）、文件暂存成功（8 秒）或鼓励类闲聊。',
      badge: '鼓励反馈',
    ),
    _PoseGuideItem(
      pose: MascotPose.salute,
      summary: '课前 15 分钟提醒（10 秒）、早间问候或考试周祝福。',
      badge: '提醒/晨间',
    ),
    _PoseGuideItem(
      pose: MascotPose.cool,
      summary: '专注计时中常驻、开始专注瞬间，或高冷风日常闲聊。',
      badge: '专注常驻',
    ),
    _PoseGuideItem(
      pose: MascotPose.lively,
      summary: '节日问候、下午问候或休息结束提醒。',
      badge: '问候/提醒',
    ),
    _PoseGuideItem(
      pose: MascotPose.coffee,
      summary: '休息中常驻、专注后喝水提醒（4 秒）、深夜犯困或熬夜类闲聊。',
      badge: '休息/深夜',
    ),
    _PoseGuideItem(
      pose: MascotPose.wink,
      summary: '戳脸蛋、晚间问候，或元气/混合风日常闲聊。',
      badge: '互动/晚间',
    ),
    _PoseGuideItem(
      pose: MascotPose.angry,
      summary: '3 秒内连戳 3 次（附带抖动），或被逗急的闲聊。',
      badge: '可关闭',
    ),
    _PoseGuideItem(
      pose: MascotPose.shocked,
      summary: '拖动窗口、文件拖入悬停，或报错/罢工类闲聊。',
      badge: '可关闭',
    ),
  ];

  static const _triggers = <_TriggerGuideItem>[
    _TriggerGuideItem(
      title: '启动问候与校历祝福',
      badge: '每日一次（节日）',
      condition: '打开应用时，按当前时段或校历节日/考试周触发。',
      effect: '节日当天只问候一次，其余按时段打招呼，停留 5–6 秒。',
      settingHint: '设置 → 互动与提醒 → 启动问候',
    ),
    _TriggerGuideItem(
      title: '摸头 / 戳脸 / 随机闲聊',
      badge: '分区互动',
      condition: '点头部（约上 28%）摸头，点脸部（28%–52%）戳脸，其余闲聊。',
      effect: '摸头点头、戳脸轻跳（间隔 3 秒）；考试周深夜摸头有彩蛋。',
      settingHint: '设置 → 互动与提醒 → 部位互动',
    ),
    _TriggerGuideItem(
      title: '连戳生气',
      badge: '可关闭',
      condition: '3 秒内连点 3 次（不会误触双击开面板）。',
      effect: '生气并左右抖动 4 秒；6 秒内继续点会简短回应 2 秒。',
      settingHint: '设置 → 互动与提醒 → 连戳生气反应',
    ),
    _TriggerGuideItem(
      title: '拖动与快捷操作',
      badge: '可关闭惊讶',
      condition: '拖动移动位置；双击打开面板；右键或长按打开菜单。',
      effect: '拖动开始时切惊讶并弹气泡（间隔 4 秒），停下自动保存位置。',
      settingHint: '设置 → 互动与提醒 → 拖动惊讶反馈',
    ),
    _TriggerGuideItem(
      title: '拖入文件（中转站）',
      badge: '重要提醒',
      highlight: true,
      condition: '文件拖到飞扬娘身上悬停或松手（非面板态）。',
      effect: '悬停自动展开抽屉；暂存成功点赞并高亮提示 8 秒。',
    ),
    _TriggerGuideItem(
      title: '专注与休息联动',
      badge: '两段衔接',
      condition: '开始、完成、休息结束或手动结束专注。',
      effect: '开始切「酷」；完成先点赞 3 秒再端咖啡 4 秒；结束回到默认姿态。',
      settingHint: '设置 → 互动与提醒 → 专注与休息自动换姿',
    ),
    _TriggerGuideItem(
      title: '课前 15 分钟提醒',
      badge: '重要提醒',
      highlight: true,
      condition: '每分钟检查；仅在桌宠或抽屉可见时触发。',
      effect: '开课前 15 分钟敬礼并高亮 10 秒，每节课提醒一次。',
      settingHint: '设置 → 互动与提醒 → 课前 15 分钟提醒',
    ),
    _TriggerGuideItem(
      title: '深夜犯困态',
      badge: '环境状态',
      condition: '23:00–04:59，且未在专注/休息或拖入文件。',
      effect: '自动保持端咖啡的犯困姿态，播完临时反应后自动恢复。',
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
        FyIn(
          index: 0,
          child: FyPanel(
            accentEdge: true,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FyEyebrow('interaction guide', slash: true),
                const SizedBox(height: 6),
                Text(
                  '飞扬娘什么时候会换姿势、说话？',
                  style: FyType.disp(
                    20,
                    weight: 700,
                    color: c.ink,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '按从左到右的优先级显示，临时反应播完会自动退回，不会改掉默认姿态。',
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: c.panel2,
                    border: Border.all(color: c.rule),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 54,
                        height: 64,
                        color: c.panel,
                        alignment: Alignment.center,
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: MascotWidget.pose(
                              poseOverride.displayPose,
                              height: 58,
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
                                    ? '当前为「关闭说话」：闲聊互动已暂停，文件拖放与课前提醒仍会提示。'
                                    : '当前为「关闭说话」：闲聊与课前提醒已暂停，文件拖放仍会提示。',
                                style: FyType.text(
                                  12,
                                  color: c.dim,
                                  height: 1.45,
                                ),
                              ),
                            ],
                            if (systemReducedMotion) ...[
                              const SizedBox(height: 4),
                              Text(
                                '系统已开启「减少动态效果」，角色动画已暂停。',
                                style: FyType.text(
                                  12,
                                  color: c.dim,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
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
        ),
        const SizedBox(height: 18),
        FyIn(
          index: 1,
          child: FySection(
            en: 'poses',
            cn: '图鉴',
            children: [
              const FyMono('双击可设为默认', size: 11),
              const SizedBox(height: 10),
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
                          child: _PoseCard(
                            item: item,
                            isDefault: item.pose == config.pose,
                            onDoubleTap: () {
                              config.setPose(item.pose);
                              showFyToast(
                                context,
                                poseOverride.isActive
                                    ? '已保存默认姿态「${item.pose.label}」（当前仍显示${poseOverride.shortLabel}姿态）'
                                    : '默认姿态已切换为「${item.pose.label}」',
                                tone: poseOverride.isActive
                                    ? FyTone.warn
                                    : FyTone.accent,
                              );
                            },
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        FyIn(
          index: 2,
          child: FySection(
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
        ),
        const FyIn(
          index: 3,
          child: FySection(
            en: 'rules',
            cn: '常见问题',
            children: [
              FyKV('单击顶不掉提醒', '上课、文件暂存等重要提醒优先级更高，期间单击不会顶掉它们'),
              FyKV('「关闭说话」还会有提示吗？', '常规互动和换姿提示会暂停；文件拖放、抽屉操作和切静音确认仍会显示'),
              FyKV('专注/休息/深夜换不了姿势', '此时右键暂不可直接换姿；设置里改的是平时默认姿态，结束后生效'),
              FyKV('角色静止不动了', '检查「设置 → 呼吸与微动效 / 上下浮动」及系统「减少动态效果」', last: true),
            ],
          ),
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
  const _PoseCard({
    required this.item,
    required this.isDefault,
    required this.onDoubleTap,
  });

  final _PoseGuideItem item;
  final bool isDefault;
  final VoidCallback onDoubleTap;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: onDoubleTap,
      child: FyPanel(
        accentEdge: isDefault,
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
                      if (isDefault)
                        const FyTag('已设为默认', tone: FyTone.accent)
                      else if (item.badge != null)
                        FyTag(item.badge!),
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
