import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../fy/fy.dart';
import '../providers/config_provider.dart';
import '../providers/schedule_provider.dart';
import '../schedule/academic_calendar.dart';
import '../schedule/course_timetable.dart';
import '../schedule/exam_info.dart';
import '../schedule/jwxt_schedule_parser.dart';
import '../schedule/scu_online_schedule_service.dart';
import '../schedule/scheduled_course.dart';
import 'weekly_timetable_grid.dart';

/// 课表 Tab：周次与状态工具条、跨行周课表、学期日期设置与在线/JSON 导入。
class ScheduleTab extends StatefulWidget {
  const ScheduleTab({super.key});

  @override
  State<ScheduleTab> createState() => _ScheduleTabState();
}

class _ScheduleTabState extends State<ScheduleTab> {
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
  bool _scheduleImportExpanded = false;
  bool? _examSectionExpandedOverride;
  bool _examBusy = false;
  String? _examError;
  String? _examStatus;
  AcademicCalendar? _academicCalendar;
  AcademicSemester? _previewMatchedSemester;
  List<ScheduledCourse>? _previewCourses;
  String? _scheduleError;
  String? _scheduleStatus;

  @override
  void initState() {
    super.initState();
    _scheduleJsonController = TextEditingController();
    _scheduleUsernameController = TextEditingController();
    _schedulePasswordController = TextEditingController();
    _onlineScheduleService = ScuOnlineScheduleService();
    unawaited(_loadOnlineScheduleSettings());
  }

  @override
  void dispose() {
    _scheduleJsonController.dispose();
    _scheduleUsernameController.dispose();
    _schedulePasswordController.dispose();
    _onlineScheduleService.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = FyColors.of(context);
    final config = context.watch<ConfigProvider>();
    final schedule = context.watch<ScheduleProvider>();
    final now = DateTime.now();
    final upcoming = schedule.nextClassAt(now);
    final startDate = schedule.semesterStartDate;
    final beforeSemesterStart = startDate != null && () {
      final start = DateTime.utc(startDate.year, startDate.month, startDate.day);
      final anchor = start.subtract(Duration(days: start.weekday % 7));
      final today = DateTime.utc(now.year, now.month, now.day);
      return today.isBefore(anchor);
    }();
    final hasCourses = schedule.courses.isNotEmpty;
    final showImport = !hasCourses || _scheduleImportExpanded;
    final activeSemester =
        (startDate != null
            ? _academicCalendar?.matchByStartDate(startDate)
            : null) ??
        _academicCalendar?.currentOrLatestSemester(now);
    final todayEvents = activeSemester?.eventsOn(now) ?? const [];
    final countdownMode = config.countdownMode;
    final filteredTodayEvents = switch (countdownMode) {
      CalendarCountdownMode.off => const <AcademicCalendarEvent>[],
      CalendarCountdownMode.all => todayEvents,
      CalendarCountdownMode.examAndVacation => todayEvents
          .where((e) => e.key == 'exam' || e.isVacation)
          .toList(),
    };
    final countdownEvent = activeSemester?.nextCountdownEvent(
      now,
      mode: countdownMode,
    );
    final countdownDays = countdownEvent == null
        ? null
        : AcademicSemester.daysBetween(now, countdownEvent.startDate);
    final activeStatusLabel = countdownMode == CalendarCountdownMode.off
        ? null
        : filteredTodayEvents.isNotEmpty
        ? '当前：${filteredTodayEvents.first.shortLabel}'
        : (countdownEvent != null && countdownDays != null)
        ? '距${countdownEvent.shortLabel}还有 $countdownDays 天'
        : null;
    final isExamWeek = todayEvents.any((e) => e.isExam);
    final examExpanded = _examSectionExpandedOverride ?? isExamWeek;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasCourses) ...[
          FyPanel(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                PopupMenuButton<int>(
                  tooltip: '切换查看周次（支持 ← / → 方向键）',
                  initialValue: schedule.currentWeek,
                  onSelected: (week) => schedule.setCurrentWeek(week),
                  itemBuilder: (context) => [
                    for (
                      var week = 1;
                      week <= schedule.maxSelectableWeek;
                      week++
                    )
                      PopupMenuItem<int>(
                        value: week,
                        child: Text(
                          week == schedule.automaticWeek
                              ? '第 $week 周（当前）'
                              : '第 $week 周',
                        ),
                      ),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          activeSemester != null
                              ? '第 ${schedule.currentWeek} / ${activeSemester.totalWeeks} 周'
                              : '第 ${schedule.currentWeek} 周',
                          style: FyType.mono(
                            11,
                            weight: 600,
                            color: colors.onAccent,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.arrow_drop_down,
                          size: 16,
                          color: colors.onAccent,
                        ),
                      ],
                    ),
                  ),
                ),
                if (activeStatusLabel != null) ...[
                  const SizedBox(width: 8),
                  FyTag(
                    activeStatusLabel,
                    tone: todayEvents.any((e) => e.isExam)
                        ? FyTone.warn
                        : FyTone.neutral,
                  ),
                ],
                if (schedule.automaticWeek != null &&
                    schedule.currentWeek != schedule.automaticWeek) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => schedule.selectAutomaticWeek(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: colors.rule),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Text(
                        '返回当前周',
                        style: FyType.mono(11, color: colors.ink2),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 12),
                Expanded(
                  child: Tooltip(
                    message: '桌宠会提前 15 分钟提醒；校区或节次无法识别时不会提醒。',
                    child: Text(
                      startDate == null
                          ? '未设置开学日期'
                          : beforeSemesterStart
                          ? '学期尚未开始'
                          : upcoming == null
                          ? '今日后续无课'
                          : '下一节：${upcoming.course.name} · ${CampusCourseTimetable.formatTime(upcoming.startsAt)}'
                                '${upcoming.meeting.location.isEmpty ? '' : ' @ ${upcoming.meeting.location}'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: FyType.mono(11, color: colors.ink2),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (activeSemester != null)
            LinearProgressIndicator(
              value: (schedule.currentWeek / activeSemester.totalWeeks).clamp(
                0.0,
                1.0,
              ),
              minHeight: 2,
              backgroundColor: colors.rule,
              color: colors.accent,
            ),
          const SizedBox(height: 8),
          WeeklyTimetableGrid(
            schedule: schedule,
            activeSemester: activeSemester,
          ),
          const SizedBox(height: 6),
          const FyMono('点击任意课程卡片查看详情 · ← / → 切换上 / 下周。', size: 10),
          const SizedBox(height: 10),
          _examSection(
            colors,
            schedule,
            now: now,
            expanded: examExpanded,
            isExamWeek: isExamWeek,
          ),
          const SizedBox(height: 10),
          FyPanel(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FyMono(
                        schedule.semesterStartDate == null
                            ? '学期开始日期：未设置'
                            : '学期开始日期：${_dateLabel(schedule.semesterStartDate!)}'
                                  '${_academicCalendar?.matchByStartDate(schedule.semesterStartDate!) != null ? '（自动识别）' : ''}',
                        size: 12,
                      ),
                      const SizedBox(height: 2),
                      FyMono(
                        schedule.automaticWeek == null
                            ? '设置后自动定位当前教学周（周日换周）。'
                            : '自动教学周：第 ${schedule.automaticWeek} 周（周日换周）',
                        size: 10,
                      ),
                    ],
                  ),
                ),
                FyButton(
                  '手动选择日期',
                  kind: FyButtonKind.ghost,
                  onPressed: () => _selectSemesterStartDate(schedule),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          FyPanel(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                const Expanded(
                  child: FyMono('登录教务系统', size: 12),
                ),
                FyButton(
                  _scheduleImportExpanded ? '收起' : '展开',
                  kind: FyButtonKind.ghost,
                  icon: _scheduleImportExpanded
                      ? Icons.expand_less
                      : Icons.expand_more,
                  onPressed: () => setState(
                    () => _scheduleImportExpanded = !_scheduleImportExpanded,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (showImport) ...[
          ..._onlineScheduleImport(colors, first: !hasCourses),
          ..._jsonScheduleImport(colors, schedule),
        ],
      ],
    );
  }

  Widget _examSection(
    FyColors colors,
    ScheduleProvider schedule, {
    required DateTime now,
    required bool expanded,
    required bool isExamWeek,
  }) {
    final exams = schedule.exams;
    final upcomingCount = exams.where((exam) => !exam.isPastAt(now)).length;
    final headerText = exams.isEmpty
        ? '考表（尚未同步）'
        : upcomingCount > 0
        ? '考表 · $upcomingCount 门待考'
        : '考表 · 全部已结束';

    return FyPanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: FyMono(headerText, size: 12, maxLines: 1),
                    ),
                    if (isExamWeek) ...[
                      const SizedBox(width: 8),
                      const FyTag('考试周', tone: FyTone.warn),
                    ],
                  ],
                ),
              ),
              FyButton(
                '同步考表',
                kind: FyButtonKind.ghost,
                busy: _examBusy,
                onPressed: _examBusy ? null : () => _syncExamPlan(schedule),
              ),
              const SizedBox(width: 8),
              FyButton(
                expanded ? '收起' : '展开',
                kind: FyButtonKind.ghost,
                icon: expanded ? Icons.expand_less : Icons.expand_more,
                onPressed: () =>
                    setState(() => _examSectionExpandedOverride = !expanded),
              ),
            ],
          ),
          if (expanded) ...[
            const SizedBox(height: 8),
            Divider(height: 1, color: colors.rule),
            const SizedBox(height: 8),
            if (_examError != null) ...[
              Text(
                _examError!,
                style: FyType.text(12, color: colors.danger, height: 1.4),
              ),
              const SizedBox(height: 6),
            ],
            if (_examStatus != null) ...[
              Text(
                _examStatus!,
                style: FyType.text(11, color: colors.accentInk, height: 1.4),
              ),
              const SizedBox(height: 6),
            ],
            if (exams.isEmpty)
              const FyMono('暂无考表数据。请先在下方登录统一认证，再点击「同步考表」。', size: 11)
            else
              for (var i = 0; i < exams.length; i++)
                _examRow(colors, exams[i], now: now, last: i == exams.length - 1),
          ],
        ],
      ),
    );
  }

  Widget _examRow(
    FyColors colors,
    ExamInfo exam, {
    required DateTime now,
    required bool last,
  }) {
    final past = exam.isPastAt(now);
    final days = exam.daysUntil(now);
    final badgeText = past
        ? '已结束'
        : days == null
        ? exam.week
        : days == 0
        ? '今天'
        : days > 0
        ? '剩 $days 天'
        : '已过';
    final badgeTone = past
        ? FyTone.neutral
        : (days != null && days <= 3)
        ? FyTone.warn
        : FyTone.accent;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: colors.rule)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exam.courseName,
                  style: FyType.text(
                    13,
                    weight: 600,
                    color: past ? colors.dim : colors.ink,
                  ),
                ),
                const SizedBox(height: 3),
                FyMono(
                  '${exam.date} ${exam.weekday} · ${exam.timeRange}',
                  size: 11,
                  color: past ? colors.dim : colors.ink2,
                ),
                const SizedBox(height: 2),
                FyMono(
                  '${exam.location} · 座位 ${exam.seatNumber}',
                  size: 10,
                  color: colors.dim,
                ),
                if (exam.tip.isNotEmpty && exam.tip != '无') ...[
                  const SizedBox(height: 2),
                  FyMono('提示：${exam.tip}', size: 10, color: colors.dim),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          FyTag(badgeText, tone: badgeTone),
        ],
      ),
    );
  }

  Future<void> _syncExamPlan(ScheduleProvider schedule) async {
    setState(() {
      _examBusy = true;
      _examError = null;
      _examStatus = '正在从教务系统读取考表…';
      _examSectionExpandedOverride = true;
    });
    try {
      final exams = await _onlineScheduleService.fetchExamPlan();
      await schedule.saveExams(exams);
      if (!mounted) return;
      setState(() {
        _examStatus = exams.isEmpty
            ? '教务系统当前暂无考试安排。'
            : '已同步 ${exams.length} 门考试安排，仅保存在本机。';
        _examError = null;
      });
    } on ScuSessionExpiredException catch (error) {
      if (!mounted) return;
      setState(() {
        _examError = '${error.message} 请在下方重新登录后再同步考表。';
        _examStatus = null;
        _scheduleImportExpanded = true;
      });
    } on ScuOnlineScheduleException catch (error) {
      if (!mounted) return;
      setState(() {
        _examError = error.message;
        _examStatus = null;
      });
    } finally {
      if (mounted) setState(() => _examBusy = false);
    }
  }

  List<Widget> _jsonScheduleImport(FyColors colors, ScheduleProvider schedule) {
    return [
      FySection(
        en: 'import',
        cn: '导入教务 JSON',
        first: false,
        children: [
          const FyMono(
            '备选方案（数据仅保存在本机，导入会替换当前课表）。导出步骤：\n'
            '1. 浏览器登录教务系统 zhjw.scu.edu.cn，进入「选课管理 → 本学期课表」。\n'
            '2. 按 F12 打开开发者工具，切到 Network（网络），刷新页面或切换学期。\n'
            '3. 找到包含 xkxx 的响应（如 calendarSemesterCurriculum 接口），点击 Response 全选复制。\n'
            '4. 粘贴到下方输入框，点击「校验并预览」确认无误后保存。',
            size: 11,
          ),
          const SizedBox(height: 10),
          FyField(
            controller: _scheduleJsonController,
            hint: '在此粘贴包含 xkxx 的 JSON',
            maxLines: 1,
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
    ];
  }

  List<Widget> _onlineScheduleImport(FyColors colors, {required bool first}) {
    return [
      FySection(
        en: 'online import',
        cn: '网页导入',
        first: first,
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
      final calendar = await AcademicCalendar.loadBundled();
      if (!mounted) return;
      setState(() => _academicCalendar = calendar);
      final schedule = context.read<ScheduleProvider>();
      final now = DateTime.now();
      if (schedule.courses.isNotEmpty && schedule.semesterStartDate == null) {
        final matched = calendar.currentOrLatestSemester(now);
        if (matched != null) {
          schedule.setCalendarTotalWeeks(matched.totalWeeks);
          await schedule.setSemesterStartDate(matched.startDate);
        }
      } else {
        final active = (schedule.semesterStartDate != null
                ? calendar.matchByStartDate(schedule.semesterStartDate!)
                : null) ??
            calendar.currentOrLatestSemester(now);
        schedule.setCalendarTotalWeeks(active?.totalWeeks);
      }
    } catch (_) {
      // Calendar asset is optional; manual date picker remains available.
    }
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
      setState(() => _scheduleError = '无法读取本机配置，请检查应用数据状态。');
    } on MissingPluginException {
      if (!mounted) return;
      setState(() => _scheduleError = '本机配置组件未就绪，请重新构建 Windows 应用。');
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
      _previewMatchedSemester = null;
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
      _previewMatchedSemester = null;
    });
    try {
      final data = await _onlineScheduleService.fetchSchedule(semester.value);
      final courses = JwxtScheduleParser.parse(jsonEncode(data));
      final matchedSemester =
          _academicCalendar?.matchByLabel(semester.label) ??
          _academicCalendar?.matchByLabel(semester.value);
      if (!mounted) return;
      final matchedHint = matchedSemester == null
          ? ''
          : '（已匹配校历开学日期 ${_dateLabel(matchedSemester.startDate)}）';
      setState(() {
        _previewCourses = courses;
        _previewMatchedSemester = matchedSemester;
        _scheduleStatus = '已读取 ${semester.label}$matchedHint，请检查预览后再保存。';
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
        _previewMatchedSemester = null;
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
    final matchedSemester =
        _previewMatchedSemester ??
        (schedule.semesterStartDate == null
            ? _academicCalendar?.currentOrLatestSemester(DateTime.now())
            : null);
    if (matchedSemester != null) {
      await schedule.setSemesterStartDate(matchedSemester.startDate);
    }
    if (!mounted) return;
    final dateInstruction = matchedSemester != null
        ? '已自动匹配${matchedSemester.name}（开学日期 ${_dateLabel(matchedSemester.startDate)}）并定位到第 ${schedule.currentWeek} 周。'
        : schedule.semesterStartDate == null
        ? '设置学期开始日期后即可自动选周。'
        : '请确认学期开始日期与这份课表一致。';
    setState(() {
      _previewCourses = null;
      _previewMatchedSemester = null;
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
}

String _dateLabel(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
