import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../fy/fy.dart';
import '../mascot/mascot_assets.dart';
import '../mascot/mascot_config.dart';
import '../mascot/mascot_widget.dart';
import '../pet/director/pet_facts.dart';
import '../providers/config_provider.dart';
import '../providers/focus_provider.dart';
import '../providers/schedule_provider.dart';
import '../schedule/course_timetable.dart';
import 'drop_hub_view.dart';
import 'network_diag_service.dart';
import 'toolbox_models.dart';
import 'toolbox_service.dart';

class ToolboxPanel extends StatefulWidget {
  const ToolboxPanel({
    super.key,
    required this.focus,
    required this.config,
    required this.schedule,
    required this.onReturnToPet,
    required this.onShowSchedule,
    this.openDropHubOnStart = false,
    this.now,
  });

  final FocusProvider focus;
  final ConfigProvider config;
  final ScheduleProvider schedule;
  final VoidCallback onReturnToPet;
  final VoidCallback onShowSchedule;
  final bool openDropHubOnStart;
  final DateTime? now;

  @override
  State<ToolboxPanel> createState() => _ToolboxPanelState();
}

class _ToolboxPanelState extends State<ToolboxPanel> {
  final _searchController = TextEditingController();
  ToolboxCategory? _category;
  bool _showCommands = false;
  bool _showNetwork = false;
  late bool _showDropHub = widget.openDropHubOnStart;
  bool _checkingNetwork = false;
  List<NetworkProbeResult> _networkResults = [];
  final _networkService = const NetworkDiagService();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Widget page;
    final String pageId;
    if (_showDropHub) {
      page = DropHubView(onBack: () => setState(() => _showDropHub = false));
      pageId = 'drop-hub';
    } else if (_showNetwork) {
      page = _networkPage();
      pageId = 'network';
    } else if (_showCommands) {
      page = _commandsPage();
      pageId = 'commands';
    } else if (_category case final category?) {
      page = _categoryPage(category);
      pageId = 'category-${category.name}';
    } else {
      page = _homePage();
      pageId = 'home';
    }

    return AnimatedSwitcher(
      duration: Fy.d(context, Fy.shutter),
      reverseDuration: Fy.d(context, Fy.sheetOut),
      switchInCurve: Fy.mech,
      switchOutCurve: Fy.mech.flipped,
      transitionBuilder: (child, animation) => AnimatedBuilder(
        animation: animation,
        builder: (context, child) => ClipRect(
          clipper: FyFractionClipper(animation.value),
          child: Transform.translate(
            offset: Offset(-8 * (1 - animation.value), 0),
            child: child,
          ),
        ),
        child: child,
      ),
      child: KeyedSubtree(key: ValueKey(pageId), child: page),
    );
  }

  Widget _homePage() {
    final query = _searchController.text;
    final results = ToolboxService.searchItems(query);
    final colors = FyColors.of(context);
    final now = widget.now ?? DateTime.now();
    final upcoming = widget.schedule.nextClassAt(now);
    final focus = widget.focus;
    final poseOverride = PetPoseOverride.resolve(
      now: now,
      basePose: widget.config.pose,
      focusPhase: focus.phase,
      focusRunning: focus.running,
      focusPoseOverrideEnabled: widget.config.focusPoseOverrideEnabled,
      lateNightSleepyEnabled: widget.config.lateNightSleepyEnabled,
    );
    final focusLabel = !focus.active
        ? '开始专注'
        : focus.running
        ? '暂停计时'
        : '继续计时';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FyIn(
          child: FyPanel(
            child: Row(
              children: [
                MascotWidget.pose(
                  poseOverride.isActive
                      ? poseOverride.displayPose
                      : widget.config.pose,
                  slot: MascotSlot.toolbox,
                  height: 82,
                  onTap: _cyclePose,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FyEyebrow('desktop companion', slash: true),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '桌面搭档',
                            style: FyType.disp(
                              17,
                              weight: 700,
                              color: colors.ink,
                            ),
                          ),
                          if (poseOverride.isActive)
                            FyTag(
                              '桌宠：${poseOverride.displayPose.label}（${poseOverride.shortLabel}）',
                              tone: FyTone.warn,
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      FyMono(
                        poseOverride.isActive
                            ? '桌宠正处于「${poseOverride.shortLabel}」，当前显示「${poseOverride.displayPose.label}」；点击只改默认姿态（${widget.config.pose.label}）'
                            : '点击飞扬娘切换默认姿态（当前：${widget.config.pose.label}）',
                        size: 10,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        FyIn(
          index: 1,
          child: FySection(
            en: 'pet shortcuts',
            cn: '桌宠快捷功能',
            first: true,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FyButton(
                    focusLabel,
                    icon: focus.active ? Icons.pause : Icons.timer_outlined,
                    onPressed: () {
                      if (focus.active) {
                        focus.toggle();
                      } else {
                        focus.start();
                      }
                    },
                  ),
                  if (focus.active)
                    FyButton(
                      '结束本轮',
                      kind: FyButtonKind.ghost,
                      icon: Icons.stop,
                      onPressed: focus.stop,
                    ),
                  FyButton(
                    '${focus.focusMinutes} 分钟',
                    kind: FyButtonKind.ghost,
                    icon: Icons.timer_outlined,
                    onPressed: focus.active ? null : focus.cycleFocusMinutes,
                  ),
                  FyButton(
                    '查看课表',
                    kind: FyButtonKind.ghost,
                    icon: Icons.calendar_month_outlined,
                    onPressed: widget.onShowSchedule,
                  ),
                  FyButton(
                    '拖放中转站 / PDF 去水印',
                    kind: FyButtonKind.ghost,
                    icon: Icons.inbox_outlined,
                    onPressed: () => setState(() => _showDropHub = true),
                  ),
                  FyButton(
                    '回到桌宠',
                    kind: FyButtonKind.ghost,
                    icon: Icons.pets_outlined,
                    onPressed: widget.onReturnToPet,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FyPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Column(
                  children: [
                    FyKV(
                      '今日专注',
                      null,
                      last: false,
                      child: Text(
                        '${focus.todayMinutes} 分钟 / ${focus.rounds} 轮'
                        '${focus.active ? ' / ${focus.clock}' : ''}',
                        style: FyType.mono(12, color: colors.ink2),
                        textAlign: TextAlign.right,
                      ),
                    ),
                    FyKV(
                      '下一节课程',
                      null,
                      last: true,
                      child: upcoming == null
                          ? Text(
                              '今日没有可识别的下一节课程',
                              style: FyType.text(12, color: colors.ink2),
                              textAlign: TextAlign.right,
                            )
                          : Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    upcoming.course.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: FyType.text(12, color: colors.ink2),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FyMono(
                                  '${CampusCourseTimetable.formatTime(upcoming.startsAt)} / '
                                  '${_minutesUntil(upcoming.startsAt)} 分钟后',
                                  size: 10,
                                  color: colors.ink2,
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        FyIn(
          index: 2,
          child: FySection(
            en: 'find a tool',
            cn: '查找工具',
            children: [
              FySearchField(
                controller: _searchController,
                hint: '搜索工具名称或用途',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              if (query.isNotEmpty)
                if (results.isEmpty)
                  Text(
                    '没有找到匹配工具，可以试试软件名称或用途。',
                    style: FyType.text(13, color: colors.dim),
                  )
                else
                  for (var index = 0; index < results.length; index++)
                    FyCome(
                      key: ValueKey(results[index].id),
                      index: index,
                      child: _toolRow(results[index]),
                    )
              else ...[
                FySection(
                  en: 'tool categories',
                  cn: '工具分类',
                  first: true,
                  children: [
                    for (
                      var index = 0;
                      index < ToolboxCategory.values.length;
                      index++
                    )
                      FyCome(
                        index: index,
                        child: FyActionRow(
                          ToolboxCategory.values[index].label,
                          meta:
                              '${ToolboxService.itemsFor(ToolboxCategory.values[index]).length} 项',
                          first: index == 0,
                          onTap: () => setState(
                            () => _category = ToolboxCategory.values[index],
                          ),
                        ),
                      ),
                  ],
                ),
                FySection(
                  en: 'diagnostics',
                  cn: '诊断与排障',
                  children: [
                    FyCome(
                      child: FyActionRow(
                        '本机网络诊断',
                        meta: '${ToolboxService.networkTargets.length} 个节点',
                        first: true,
                        onTap: () => setState(() => _showNetwork = true),
                      ),
                    ),
                    FyCome(
                      index: 1,
                      child: FyActionRow(
                        '排障命令',
                        meta: '${ToolboxService.commands.length} 条',
                        onTap: () => setState(() => _showCommands = true),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const FyMono('不托管安装包；第三方来源会单独标注。下载前请核对来源、签名或校验值与设备架构。', size: 10),
      ],
    );
  }

  Widget _categoryPage(ToolboxCategory category) {
    final items = ToolboxService.itemsFor(category);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backRow(category.label, () => setState(() => _category = null)),
        FySection(
          en: 'tool directory',
          cn: category.label,
          first: true,
          children: [
            FyMono(category.description, size: 11),
            const SizedBox(height: 8),
            for (var index = 0; index < items.length; index++)
              FyCome(
                key: ValueKey(items[index].id),
                index: index,
                child: _toolRow(items[index]),
              ),
          ],
        ),
      ],
    );
  }

  Widget _toolRow(ToolboxItem item) => FyActionRow(
    item.name,
    meta: !item.isOfficialSource
        ? '第三方来源'
        : item.isOpenSource
        ? '开源'
        : null,
    onTap: () => _showToolDetails(item),
  );

  Widget _commandsPage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backRow('排障命令', () => setState(() => _showCommands = false)),
        const FyNotice('这里只复制命令，不会自动执行。请先阅读每条命令的权限和影响说明。', tone: FyTone.warn),
        FySection(
          en: 'windows commands',
          cn: '常用维护命令',
          first: true,
          children: [
            for (var index = 0; index < ToolboxService.commands.length; index++)
              FyCome(
                index: index,
                child: _commandCard(
                  ToolboxService.commands[index],
                  first: index == 0,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _commandCard(TroubleshootCommand command, {required bool first}) {
    final colors = FyColors.of(context);
    final riskTone = switch (command.risk) {
      CommandRisk.safe => FyTone.neutral,
      CommandRisk.caution => FyTone.warn,
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: colors.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  command.title,
                  style: FyType.text(13, weight: 600, color: colors.ink),
                ),
              ),
              FyTag(command.risk.label, tone: riskTone),
              if (command.requiresAdmin) ...[
                const SizedBox(width: 6),
                const FyTag('管理员', tone: FyTone.warn),
              ],
            ],
          ),
          const SizedBox(height: 5),
          FyMono(command.description, size: 10),
          const SizedBox(height: 7),
          SelectableText(
            command.command,
            style: FyType.mono(11, color: colors.accentInk),
          ),
          const SizedBox(height: 5),
          FyMono(command.steps, size: 10),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FyButton(
              '复制命令',
              kind: FyButtonKind.ghost,
              icon: Icons.copy,
              onPressed: () => _copyText(
                command.command,
                command.requiresAdmin ? '已复制。请在管理员终端中运行。' : '命令已复制。',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _networkPage() {
    final summary = _networkService.evaluate(_networkResults);
    final domesticTargets = ToolboxService.networkTargets
        .where((target) => target.kind != ProbeKind.international)
        .toList();
    final internationalTargets = ToolboxService.networkTargets
        .where((target) => target.kind == ProbeKind.international)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backRow('本机网络检查', () => setState(() => _showNetwork = false)),
        FySection(
          en: 'network status',
          cn: '网络连通性',
          first: true,
          children: [
            const FyMono(
              '只检测固定域名与端口，不发送账号、密码或课表数据。海外节点仅供参考，不影响国内网络状态判断。',
              size: 11,
            ),
            const SizedBox(height: 8),
            FyPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(summary.title, style: FyType.text(14, weight: 600)),
                  const SizedBox(height: 4),
                  FyMono(summary.description, size: 11),
                ],
              ),
            ),
            const SizedBox(height: 10),
            FyButton(
              _checkingNetwork ? '正在检测' : '开始检测',
              icon: Icons.wifi_tethering,
              busy: _checkingNetwork,
              onPressed: _checkingNetwork ? null : _runNetworkCheck,
            ),
            if (_checkingNetwork || _networkResults.isNotEmpty) ...[
              const SizedBox(height: 10),
              FyProgress(
                value:
                    _networkResults.length /
                    ToolboxService.networkTargets.length,
              ),
              const SizedBox(height: 5),
              FyMono(
                '已完成 ${_networkResults.length}/${ToolboxService.networkTargets.length} 个节点',
                size: 10,
              ),
            ],
          ],
        ),
        FySection(
          en: 'domestic and campus',
          cn: '校内与国内节点',
          children: [
            for (var index = 0; index < domesticTargets.length; index++)
              FyCome(
                index: index,
                child: _networkRow(
                  domesticTargets[index],
                  last: index == domesticTargets.length - 1,
                ),
              ),
          ],
        ),
        FySection(
          en: 'international network',
          cn: '国际节点（仅供参考）',
          children: [
            for (var index = 0; index < internationalTargets.length; index++)
              FyCome(
                index: index,
                child: _networkRow(
                  internationalTargets[index],
                  last: index == internationalTargets.length - 1,
                ),
              ),
            const FyMono('结果仅表示 TCP 端口可连接；国际节点可能受地区、运营商或校园策略影响。', size: 10),
          ],
        ),
      ],
    );
  }

  Widget _networkRow(NetworkProbeTarget target, {required bool last}) {
    NetworkProbeResult? result;
    for (final item in _networkResults) {
      if (item.target.host == target.host) {
        result = item;
        break;
      }
    }
    final colors = FyColors.of(context);
    return FyKV(
      target.name,
      null,
      last: last,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Expanded(
            child: FyMono(
              '${target.kind.label} │ ${target.host}:${target.port}',
              size: 9,
              maxLines: 1,
            ),
          ),
          if (result == null)
            FyMono(_checkingNetwork ? '检测中' : '未检测', size: 10)
          else ...[
            Icon(
              result.success ? Icons.check_circle : Icons.remove_circle_outline,
              size: 14,
              color: result.success ? colors.ok : colors.warn,
            ),
            const SizedBox(width: 4),
            FyMono(
              result.success ? '${result.elapsedMilliseconds} ms' : '不可达',
              size: 10,
              color: result.success ? colors.dim : colors.warn,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _runNetworkCheck() async {
    setState(() {
      _checkingNetwork = true;
      _networkResults = [];
    });
    try {
      await for (final result in _networkService.run()) {
        if (!mounted) return;
        setState(() => _networkResults.add(result));
      }
    } finally {
      if (mounted) setState(() => _checkingNetwork = false);
    }
  }

  Widget _backRow(String title, VoidCallback onBack) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: FyButton(
      '返回工具箱',
      kind: FyButtonKind.ghost,
      icon: Icons.arrow_back,
      onPressed: onBack,
    ),
  );

  Future<void> _showToolDetails(ToolboxItem item) async {
    final colors = FyColors.of(context);
    await showFyDialog<void>(
      context,
      builder: (dialogContext) => FyDialog(
        en: 'tool details',
        title: item.name,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (item.isOpenSource) const FyTag('开源'),
                if (!item.isOfficialSource)
                  const FyTag('第三方来源', tone: FyTone.neutral),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              item.description,
              style: FyType.text(14, color: colors.ink2, height: 1.5),
            ),
            const SizedBox(height: 8),
            Text(
              item.detail,
              style: FyType.text(12, color: colors.dim, height: 1.45),
            ),
            if (item.tags.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final tag in item.tags) FyTag(tag)],
              ),
            ],
            const SizedBox(height: 8),
            FyMono(Uri.parse(item.officialUrl).host, size: 10),
          ],
        ),
        actions: [
          FyButton(
            '复制官网',
            kind: FyButtonKind.ghost,
            icon: Icons.copy,
            onPressed: () => _copyText(item.officialUrl, '官网链接已复制。'),
          ),
          if (item.downloadUrl != null && item.downloadUrl != item.officialUrl)
            FyButton(
              '下载页',
              kind: FyButtonKind.ghost,
              icon: Icons.open_in_new,
              onPressed: () {
                Navigator.of(dialogContext, rootNavigator: true).pop();
                unawaited(_openUrl(item.downloadUrl!));
              },
            ),
          FyButton(
            '访问官网',
            icon: Icons.open_in_new,
            onPressed: () {
              Navigator.of(dialogContext, rootNavigator: true).pop();
              unawaited(_openUrl(item.officialUrl));
            },
          ),
        ],
      ),
    );
  }

  Future<void> _copyText(String text, String successMessage) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException catch (error) {
      if (mounted) {
        _showMessage('复制失败：${error.message ?? '剪贴板不可用'}', tone: FyTone.warn);
      }
      return;
    }
    if (mounted) _showMessage(successMessage);
  }

  Future<void> _openUrl(String url) async {
    try {
      await ToolboxService.openUrl(url);
    } on ProcessException catch (error) {
      if (mounted) _showMessage('无法打开链接：${error.message}', tone: FyTone.warn);
    } on ArgumentError catch (error) {
      if (mounted) _showMessage('链接无效：$error', tone: FyTone.warn);
    }
  }

  Future<void> _cyclePose() async {
    const poses = MascotPose.values;
    final next = poses[(widget.config.pose.index + 1) % poses.length];
    await widget.config.setPose(next);
    if (!mounted) return;
    final override = PetPoseOverride.resolve(
      now: widget.now ?? DateTime.now(),
      basePose: next,
      focusPhase: widget.focus.phase,
      focusRunning: widget.focus.running,
      focusPoseOverrideEnabled: widget.config.focusPoseOverrideEnabled,
      lateNightSleepyEnabled: widget.config.lateNightSleepyEnabled,
    );
    if (override.isActive) {
      _showMessage(
        '已设为默认姿态「${next.label}」，当前桌宠因${override.shortLabel}仍显示「${override.displayPose.label}」',
        tone: FyTone.warn,
      );
    } else {
      _showMessage('默认姿态已切换为「${next.label}」');
    }
  }

  int _minutesUntil(DateTime time) {
    final seconds = time.difference(DateTime.now()).inSeconds;
    return seconds <= 0 ? 0 : (seconds / 60).ceil();
  }

  void _showMessage(String message, {FyTone tone = FyTone.accent}) {
    showFyToast(context, message, tone: tone);
  }
}
