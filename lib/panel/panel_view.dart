import 'dart:async';
import 'dart:convert';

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
import '../providers/schedule_provider.dart';
import '../schedule/course_timetable.dart';
import '../schedule/jwxt_schedule_parser.dart';
import '../schedule/scu_online_schedule_service.dart';
import '../schedule/scheduled_course.dart';
import '../toolbox/toolbox_panel.dart';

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
    FyTabItem(en: 'focus', zh: '专注'),
    FyTabItem(en: 'schedule', zh: '课表'),
    FyTabItem(en: 'toolbox', zh: '工具箱'),
    FyTabItem(en: 'settings', zh: '设置'),
    FyTabItem(en: 'about', zh: '关于'),
  ];

  late int _tab = widget.initialTab;
  late final TextEditingController _scheduleJsonController;
  late final TextEditingController _scheduleUsernameController;
  late final TextEditingController _schedulePasswordController;
  late final ScuOnlineScheduleService _onlineScheduleService;
  List<ScuSemesterOption> _semesters = [];
  ScuSemesterOption? _selectedSemester;
  bool _rememberSchedulePassword = false;
  bool _hasSavedScheduleCredentials = false;
  bool _autoRenewSchedule = false;
  bool _onlineScheduleBusy = false;
  List<ScheduledCourse>? _previewCourses;
  String? _scheduleError;
  String? _scheduleStatus;
  Timer? _scheduleClockTimer;

  @override
  void initState() {
    super.initState();
    _scheduleJsonController = TextEditingController();
    _scheduleUsernameController = TextEditingController();
    _schedulePasswordController = TextEditingController();
    _onlineScheduleService = ScuOnlineScheduleService();
    _scheduleClockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && (_tab == 1 || _tab == 2)) setState(() {});
    });
    unawaited(_loadOnlineScheduleSettings());
  }

  @override
  void dispose() {
    _scheduleJsonController.dispose();
    _scheduleUsernameController.dispose();
    _schedulePasswordController.dispose();
    _onlineScheduleService.close();
    _scheduleClockTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final focus = context.watch<FocusProvider>();
    final config = context.watch<ConfigProvider>();
    final schedule = context.watch<ScheduleProvider>();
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
                            children: _content(
                              context,
                              focus,
                              config,
                              schedule,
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
    ScheduleProvider schedule,
  ) => switch (_tab) {
    0 => _focus(context, focus),
    1 => _schedule(context, schedule),
    2 => [
      ToolboxPanel(
        focus: focus,
        config: config,
        schedule: schedule,
        onReturnToPet: widget.onClose,
        onShowSchedule: () => setState(() => _tab = 1),
        openDropHubOnStart: widget.openDropHubOnStart,
      ),
    ],
    3 => _settings(context, config),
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

  List<Widget> _schedule(BuildContext context, ScheduleProvider schedule) {
    final colors = FyColors.of(context);
    final now = DateTime.now();
    final upcoming = schedule.nextClassAt(now);
    final startDate = schedule.semesterStartDate;
    final beforeSemesterStart =
        startDate != null &&
        DateTime.utc(now.year, now.month, now.day).isBefore(
          DateTime.utc(startDate.year, startDate.month, startDate.day),
        );

    return [
      ..._onlineScheduleImport(),
      FySection(
        en: 'import',
        cn: '导入教务 JSON',
        first: false,
        children: [
          const FyMono(
            '数据只保存在本机。粘贴教务处导出的 xkxx JSON，先预览再保存；'
            '确认导入会替换当前课表。',
            size: 12,
          ),
          const SizedBox(height: 12),
          FyField(
            controller: _scheduleJsonController,
            hint: '在此粘贴包含 xkxx 的 JSON',
            maxLines: 8,
            onChanged: (_) {
              if (_previewCourses != null ||
                  _scheduleError != null ||
                  _scheduleStatus != null) {
                setState(() {
                  _previewCourses = null;
                  _scheduleError = null;
                  _scheduleStatus = null;
                });
              }
            },
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FyButton(
                '从剪贴板粘贴',
                kind: FyButtonKind.ghost,
                onPressed: _pasteSchedule,
              ),
              FyButton('校验并预览', onPressed: _previewSchedule),
              if (_previewCourses != null)
                FyButton('保存导入', onPressed: () => _saveSchedule(schedule)),
            ],
          ),
          if (_scheduleError != null) ...[
            const SizedBox(height: 8),
            Text(
              _scheduleError!,
              style: FyType.text(12, color: colors.danger, height: 1.4),
            ),
          ],
          if (_scheduleStatus != null) ...[
            const SizedBox(height: 8),
            Text(
              _scheduleStatus!,
              style: FyType.text(12, color: colors.accentInk, height: 1.4),
            ),
          ],
          if (_previewCourses != null) ...[
            const SizedBox(height: 12),
            FyTag('预览 · ${_previewCourses!.length} 门课程'),
            const SizedBox(height: 8),
            for (final course in _previewCourses!.take(6))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: FyMono(
                  '${course.name} · ${course.meetings.length} 个上课安排',
                  size: 11,
                  maxLines: 1,
                ),
              ),
            if (_previewCourses!.length > 6)
              FyMono('另有 ${_previewCourses!.length - 6} 门课程', size: 11),
          ],
        ],
      ),
      if (schedule.courses.isNotEmpty) ...[
        FySection(
          en: 'timetable',
          cn: '第 ${schedule.currentWeek} 周安排',
          children: [
            const FyMono('今日下一节', size: 12),
            const SizedBox(height: 6),
            if (startDate == null)
              const FyMono('设置学期开始日期后即可计算今日课程。', size: 11)
            else if (beforeSemesterStart)
              const FyMono('学期尚未开始。', size: 11)
            else if (upcoming == null)
              const FyMono('今天没有可计算的后续课程。', size: 11)
            else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      upcoming.course.name,
                      style: FyType.text(13, weight: 500, color: colors.ink),
                    ),
                  ),
                  FyTag(
                    '${CampusCourseTimetable.formatTime(upcoming.startsAt)}'
                    '–${CampusCourseTimetable.formatTime(upcoming.endsAt)}',
                  ),
                ],
              ),
              if (upcoming.meeting.location.isNotEmpty ||
                  upcoming.course.teacher.isNotEmpty)
                FyMono(
                  [
                    upcoming.meeting.location,
                    upcoming.course.teacher,
                  ].where((part) => part.isNotEmpty).join(' · '),
                  size: 10,
                  maxLines: 1,
                ),
            ],
            const FyMono('桌宠会提前 15 分钟提醒；校区或节次无法识别时不会提醒。', size: 10),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FyMono(
                    schedule.semesterStartDate == null
                        ? '学期开始日期：未设置'
                        : '学期开始日期：${_dateLabel(schedule.semesterStartDate!)}',
                    size: 12,
                  ),
                ),
                FyButton(
                  '选择日期',
                  kind: FyButtonKind.ghost,
                  onPressed: () => _selectSemesterStartDate(schedule),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (schedule.automaticWeek == null)
              const FyMono('设置学期开始日期后即可自动选择当前教学周。', size: 11)
            else ...[
              Row(
                children: [
                  Expanded(
                    child: FyMono(
                      '自动教学周：第 ${schedule.automaticWeek} 周（周日换周）',
                      size: 11,
                    ),
                  ),
                  if (schedule.currentWeek != schedule.automaticWeek)
                    FyButton(
                      '回到自动周',
                      kind: FyButtonKind.ghost,
                      onPressed: () => schedule.selectAutomaticWeek(),
                    ),
                ],
              ),
              const SizedBox(height: 4),
            ],
            Row(
              children: [
                const Expanded(child: FyMono('查看周次', size: 12)),
                DropdownButton<int>(
                  value: schedule.currentWeek,
                  items: [
                    for (
                      var week = 1;
                      week <= schedule.maxSelectableWeek;
                      week++
                    )
                      DropdownMenuItem(value: week, child: Text('第 $week 周')),
                  ],
                  onChanged: (week) {
                    if (week != null) schedule.setCurrentWeek(week);
                  },
                ),
              ],
            ),
            const FyMono('可切换周次浏览课表；设置开学日期后会按日期自动定位当前周。', size: 11),
            const SizedBox(height: 10),
            _weeklyGrid(context, schedule),
          ],
        ),
      ],
    ];
  }

  /// 7 天 × 12 节课表网格。同一时段的多门课程纵向并列，
  /// 跨节课程只在首节写课名，后续节次用色条延续，便于看出冲突。
  Widget _weeklyGrid(BuildContext context, ScheduleProvider schedule) {
    final colors = FyColors.of(context);
    const dayLabels = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final today = DateTime.now().weekday;
    final cells = <int, Map<int, List<({ScheduledCourse course, CourseMeeting meeting})>>>{
      for (var day = 1; day <= 7; day++)
        day: {
          for (var section = 1; section <= 12; section++)
            section: <({ScheduledCourse course, CourseMeeting meeting})>[],
        },
    };

    for (var day = 1; day <= 7; day++) {
      for (final course in _coursesForDay(schedule, day)) {
        for (final meeting in schedule.meetingsFor(course, day)) {
          final start = meeting.startSection.clamp(1, 12);
          final end = meeting.endSection.clamp(1, 12);
          for (var section = start; section <= end; section++) {
            cells[day]![section]!.add((course: course, meeting: meeting));
          }
        }
      }
    }

    Widget sectionCell(int day, int section) {
      final entries = cells[day]![section] ?? const [];
      return Container(
        height: 56,
        padding: const EdgeInsets.all(3),
        color: day == today ? colors.panel2 : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final entry in entries.take(3)) ...[
              if (section == entry.meeting.startSection)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Tooltip(
                    message: [
                      entry.meeting.location,
                      entry.course.teacher,
                    ].where((part) => part.isNotEmpty).join(' · '),
                    child: Text(
                      entry.course.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FyType.text(9, weight: 600, color: colors.ink),
                    ),
                  ),
                )
              else
                Container(
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 2),
                  decoration: BoxDecoration(
                    color: colors.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ],
            if (entries.length > 3)
              FyMono('+${entries.length - 3}', size: 8, color: colors.dim),
          ],
        ),
      );
    }

    return FyPanel(
      padding: const EdgeInsets.all(8),
      child: Table(
        border: TableBorder.all(color: colors.rule, width: 1),
        columnWidths: const {
          0: FixedColumnWidth(26),
          1: FlexColumnWidth(),
          2: FlexColumnWidth(),
          3: FlexColumnWidth(),
          4: FlexColumnWidth(),
          5: FlexColumnWidth(),
          6: FlexColumnWidth(),
          7: FlexColumnWidth(),
        },
        children: [
          TableRow(
            children: [
              const SizedBox(height: 24),
              for (var day = 1; day <= 7; day++)
                Center(
                  child: Text(
                    dayLabels[day - 1],
                    style: FyType.mono(
                      10,
                      weight: 600,
                      color: day == today ? colors.accentInk : colors.ink2,
                    ),
                  ),
                ),
            ],
          ),
          for (var section = 1; section <= 12; section++)
            TableRow(
              children: [
                SizedBox(
                  height: 56,
                  child: Center(
                    child: Text(
                      '$section',
                      style: FyType.mono(10, color: colors.dim),
                    ),
                  ),
                ),
                for (var day = 1; day <= 7; day++) sectionCell(day, section),
              ],
            ),
        ],
      ),
    );
  }

  List<Widget> _onlineScheduleImport() {
    final colors = FyColors.of(context);
    return [
      FySection(
        en: 'online import',
        cn: '网页导入',
        first: true,
        children: [
          Text(
            '需要校园网或 VPN。教务课表接口使用 HTTP，课表请求和会话 Cookie '
            '可能以明文传输，请勿在公共网络使用。统一认证密码经 HTTPS + SM2 '
            '提交；验证码由本机 OCR 识别。',
            style: FyType.text(12, color: colors.ink2, height: 1.45),
          ),
          const SizedBox(height: 8),
          const FyMono(
            'Access Token 仅保存在内存。登录成功后才会保存勾选的账号密码；'
            '取消勾选可移除凭据。自动续期由本机 OCR 完成。',
            size: 11,
          ),
          const SizedBox(height: 12),
          FyField(
            controller: _scheduleUsernameController,
            label: '统一认证学号',
            hint: '输入川大学号',
            enabled: !_onlineScheduleBusy,
          ),
          const SizedBox(height: 10),
          FyFieldBox(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: TextField(
              controller: _schedulePasswordController,
              enabled: !_onlineScheduleBusy,
              obscureText: true,
              style: FyType.text(15, color: colors.ink, height: 1.3),
              decoration: InputDecoration.collapsed(
                hintText: '统一认证密码',
                hintStyle: FyType.text(15, color: colors.dim, height: 1.3),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Checkbox(
                value: _rememberSchedulePassword,
                onChanged: _onlineScheduleBusy
                    ? null
                    : (value) => _setRememberSchedulePassword(value ?? false),
              ),
              const Expanded(child: FyMono('记住密码（Windows 凭据管理器）', size: 11)),
            ],
          ),
          Row(
            children: [
              Checkbox(
                value: _autoRenewSchedule,
                onChanged: _onlineScheduleBusy || !_rememberSchedulePassword
                    ? null
                    : (value) => _setAutoRenewSchedule(value ?? false),
              ),
              const Expanded(child: FyMono('允许验证码 OCR 自动续期', size: 11)),
            ],
          ),
          FyButton(
            '登录并获取学期',
            busy: _onlineScheduleBusy,
            onPressed: _onlineScheduleBusy ? null : _loginOnlineSchedule,
          ),
          if (_semesters.isNotEmpty) ...[
            const SizedBox(height: 10),
            DropdownButton<String>(
              isExpanded: true,
              value: _selectedSemester?.value,
              items: [
                for (final semester in _semesters)
                  DropdownMenuItem(
                    value: semester.value,
                    child: Text(semester.label),
                  ),
              ],
              onChanged: _onlineScheduleBusy
                  ? null
                  : (value) {
                      if (value == null) return;
                      setState(() {
                        _selectedSemester = _semesters.firstWhere(
                          (semester) => semester.value == value,
                        );
                        _previewCourses = null;
                        _scheduleError = null;
                        _scheduleStatus = null;
                      });
                    },
            ),
            const SizedBox(height: 8),
            FyButton(
              '获取课表预览',
              busy: _onlineScheduleBusy,
              onPressed: _onlineScheduleBusy ? null : _fetchOnlineSchedule,
            ),
          ],
        ],
      ),
    ];
  }

  Future<void> _loadOnlineScheduleSettings() async {
    try {
      await _onlineScheduleService.initialize();
      final credentials = await _onlineScheduleService.loadSavedCredentials();
      if (!mounted) return;
      setState(() {
        if (credentials != null) {
          _scheduleUsernameController.text = credentials.username;
          _schedulePasswordController.text = credentials.password;
        }
        _hasSavedScheduleCredentials = credentials != null;
        _rememberSchedulePassword = credentials != null;
        _autoRenewSchedule =
            credentials != null && _onlineScheduleService.autoRenewEnabled;
      });
    } on ScuOnlineScheduleException catch (error) {
      if (!mounted) return;
      setState(() => _scheduleError = error.message);
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _scheduleError = '无法读取本机配置，请检查应用数据状态。';
      });
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _scheduleError = '本机配置组件未就绪，请重新构建 Windows 应用。';
      });
    }
  }

  Future<void> _setRememberSchedulePassword(bool remember) async {
    if (remember) {
      setState(() => _rememberSchedulePassword = true);
      return;
    }

    final hadSavedCredentials = _hasSavedScheduleCredentials;
    setState(() => _onlineScheduleBusy = true);
    try {
      await _onlineScheduleService.clearSavedCredentials();
      if (!mounted) return;
      setState(() {
        _rememberSchedulePassword = false;
        _hasSavedScheduleCredentials = false;
        _autoRenewSchedule = false;
        if (hadSavedCredentials) {
          _schedulePasswordController.clear();
        }
        _scheduleStatus = hadSavedCredentials
            ? '已从 Windows 凭据管理器移除保存的密码。'
            : null;
        _scheduleError = null;
      });
    } on ScuOnlineScheduleException catch (error) {
      _showOnlineScheduleError(error.message);
    } on PlatformException {
      _showOnlineScheduleError('Windows 凭据管理器或本机配置操作失败。');
    } on MissingPluginException {
      _showOnlineScheduleError('本机配置组件未就绪，请重新构建 Windows 应用。');
    } finally {
      if (mounted) setState(() => _onlineScheduleBusy = false);
    }
  }

  Future<void> _setAutoRenewSchedule(bool enabled) async {
    if (!_hasSavedScheduleCredentials) {
      setState(() => _autoRenewSchedule = enabled);
      return;
    }

    final previous = _autoRenewSchedule;
    setState(() {
      _onlineScheduleBusy = true;
      _autoRenewSchedule = enabled;
    });
    try {
      await _onlineScheduleService.setAutoRenewEnabled(enabled);
    } on ScuOnlineScheduleException catch (error) {
      _showOnlineScheduleError(error.message);
      if (mounted) setState(() => _autoRenewSchedule = previous);
    } on PlatformException {
      _showOnlineScheduleError('无法保存自动续期设置，请检查系统状态。');
      if (mounted) setState(() => _autoRenewSchedule = previous);
    } on MissingPluginException {
      _showOnlineScheduleError('本机配置组件未就绪，请重新构建 Windows 应用。');
      if (mounted) setState(() => _autoRenewSchedule = previous);
    } finally {
      if (mounted) setState(() => _onlineScheduleBusy = false);
    }
  }

  Future<void> _loginOnlineSchedule() async {
    setState(() {
      _onlineScheduleBusy = true;
      _scheduleError = null;
      _scheduleStatus = '正在本机识别验证码并登录统一认证…';
      _previewCourses = null;
    });
    try {
      final semesters = await _onlineScheduleService.loginAndFetchSemesters(
        username: _scheduleUsernameController.text,
        password: _schedulePasswordController.text,
        rememberPassword: _rememberSchedulePassword,
        autoRenew: _autoRenewSchedule,
      );
      if (!mounted) return;
      setState(() {
        _semesters = semesters;
        _hasSavedScheduleCredentials = _rememberSchedulePassword;
        _selectedSemester = semesters.firstWhere(
          (semester) => semester.selected,
          orElse: () => semesters.last,
        );
        _scheduleStatus = '已登录并获取学期列表；请选择要导入的学期。';
        _scheduleError = null;
      });
    } on ScuOnlineScheduleException catch (error) {
      _showOnlineScheduleError(error.message);
    } on FormatException {
      _showOnlineScheduleError('服务器返回格式异常，请稍后重试或使用 JSON 导入。');
    } on PlatformException {
      _showOnlineScheduleError('Windows 凭据管理器或本机配置操作失败。');
    } on MissingPluginException {
      _showOnlineScheduleError('本机配置组件未就绪，请重新构建 Windows 应用。');
    } on ArgumentError {
      _showOnlineScheduleError('统一认证加密参数无效，请重试。');
    } finally {
      if (mounted) setState(() => _onlineScheduleBusy = false);
    }
  }

  Future<void> _fetchOnlineSchedule() async {
    final semester = _selectedSemester;
    if (semester == null) return;
    setState(() {
      _onlineScheduleBusy = true;
      _scheduleError = null;
      _scheduleStatus = '正在从教务系统读取课表…';
      _previewCourses = null;
    });
    try {
      final data = await _onlineScheduleService.fetchSchedule(semester.value);
      final courses = JwxtScheduleParser.parse(jsonEncode(data));
      if (!mounted) return;
      setState(() {
        _previewCourses = courses;
        _scheduleStatus = '已读取 ${semester.label}，请检查预览后再保存。';
        _scheduleError = null;
        _autoRenewSchedule = _onlineScheduleService.autoRenewEnabled;
      });
    } on ScuOnlineScheduleException catch (error) {
      _showOnlineScheduleError(error.message);
    } on FormatException {
      _showOnlineScheduleError('教务课表数据格式无效，请使用 JSON 导入并检查数据。');
    } on PlatformException {
      _showOnlineScheduleError('Windows 凭据管理器或本机配置操作失败。');
    } on MissingPluginException {
      _showOnlineScheduleError('本机配置组件未就绪，请重新构建 Windows 应用。');
    } finally {
      if (mounted) setState(() => _onlineScheduleBusy = false);
    }
  }

  void _showOnlineScheduleError(String message) {
    if (!mounted) return;
    setState(() {
      _scheduleError = message;
      _scheduleStatus = null;
      _autoRenewSchedule = _onlineScheduleService.autoRenewEnabled;
    });
  }

  Future<void> _pasteSchedule() async {
    final data = await Clipboard.getData('text/plain');
    if (!mounted) return;
    final text = data?.text;
    if (text == null || text.trim().isEmpty) {
      setState(() {
        _scheduleError = '剪贴板没有可用的文本。';
        _scheduleStatus = null;
        _previewCourses = null;
      });
      return;
    }
    setState(() {
      _scheduleJsonController.text = text;
      _scheduleError = null;
      _scheduleStatus = null;
      _previewCourses = null;
    });
  }

  void _previewSchedule() {
    try {
      final courses = JwxtScheduleParser.parse(_scheduleJsonController.text);
      setState(() {
        _previewCourses = courses;
        _scheduleError = null;
        _scheduleStatus = null;
      });
    } on FormatException catch (error) {
      setState(() {
        _previewCourses = null;
        _scheduleError = error.message.toString();
        _scheduleStatus = null;
      });
    }
  }

  Future<void> _saveSchedule(ScheduleProvider schedule) async {
    final courses = _previewCourses;
    if (courses == null) return;
    if (schedule.courses.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('替换当前课表？'),
          content: const Text('保存后将用这份课表替换本机已有数据。若导入的是新学期，请更新学期开始日期。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('替换'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await schedule.saveCourses(courses);
    if (!mounted) return;
    final dateInstruction = schedule.semesterStartDate == null
        ? '设置学期开始日期后即可自动选周。'
        : '请确认学期开始日期与这份课表一致。';
    setState(() {
      _previewCourses = null;
      _scheduleJsonController.clear();
      _scheduleStatus = '已保存 ${courses.length} 门课程，仅保存在本机。$dateInstruction';
      _scheduleError = null;
    });
  }

  Future<void> _selectSemesterStartDate(ScheduleProvider schedule) async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: schedule.semesterStartDate ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: '选择学期开始日期',
    );
    if (selected == null || !mounted) return;
    await schedule.setSemesterStartDate(selected);
  }

  List<ScheduledCourse> _coursesForDay(ScheduleProvider schedule, int day) {
    final courses = schedule.courses
        .where((course) => schedule.meetingsFor(course, day).isNotEmpty)
        .toList();
    int firstSection(ScheduledCourse course) => schedule
        .meetingsFor(course, day)
        .map((meeting) => meeting.startSection)
        .reduce((a, b) => a < b ? a : b);
    courses.sort((a, b) => firstSection(a).compareTo(firstSection(b)));
    return courses;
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
              config.setPose(values[(config.pose.index + 1) % values.length]);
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
                    '住在桌面角落的一只飞扬娘：专注计时、本地课表导入、自动选周、下一节提醒，'
                    '还有面向日常使用的系统工具、排障与桌宠快捷功能。'
                    '与云上飞扬的业务和大修系统无关，只借用形象。',
                    style: FyType.text(13, color: c.dim, height: 1.6),
                  ),
                  const SizedBox(height: 12),
                  const Row(
                    children: [
                      FyTag('v0.1.0'),
                      SizedBox(width: 6),
                      FyTag('STAGE 7'),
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
        cn: '当前进度',
        children: [
          FyKV('课表 · 自动选周', '已实现'),
          FyKV('课表 · 下一节提醒', '已接入，待实测'),
          FyKV('在线拉取', '真实环境待验证'),
          FyKV('工具箱', '用户工具与桌宠快捷功能', last: true),
        ],
      ),
      const SizedBox(height: 16),
      const FyMono('AGPL-3.0 · 课表解析与认证复用自 Bugaoshan', size: 10),
    ];
  }
}

/// 秒数转 mm:ss。
String _mmss(int total) {
  final m = (total ~/ 60).toString().padLeft(2, '0');
  final s = (total % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

String _dateLabel(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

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
