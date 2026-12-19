/// 单门考试信息模型，从川大教务系统考表 HTML 解析。
class ExamInfo {
  const ExamInfo({
    required this.courseName,
    required this.week,
    required this.date,
    required this.weekday,
    required this.timeRange,
    required this.location,
    required this.seatNumber,
    required this.ticketNumber,
    required this.tip,
  });

  final String courseName;
  final String week;
  final String date;
  final String weekday;
  final String timeRange;
  final String location;
  final String seatNumber;
  final String ticketNumber;
  final String tip;

  factory ExamInfo.fromJson(Map<String, Object?> json) => ExamInfo(
    courseName: (json['courseName'] as String?) ?? '未知',
    week: (json['week'] as String?) ?? '未知',
    date: (json['date'] as String?) ?? '未知',
    weekday: (json['weekday'] as String?) ?? '未知',
    timeRange: (json['timeRange'] as String?) ?? '未知',
    location: (json['location'] as String?) ?? '未知',
    seatNumber: (json['seatNumber'] as String?) ?? '未知',
    ticketNumber: (json['ticketNumber'] as String?) ?? '',
    tip: (json['tip'] as String?) ?? '无',
  );

  Map<String, Object?> toJson() => {
    'courseName': courseName,
    'week': week,
    'date': date,
    'weekday': weekday,
    'timeRange': timeRange,
    'location': location,
    'seatNumber': seatNumber,
    'ticketNumber': ticketNumber,
    'tip': tip,
  };

  /// 按给定时间判断考试是否已结束。
  bool isPastAt(DateTime now) {
    final dateParsed = DateTime.tryParse(date);
    if (dateParsed == null) return false;
    final timeParts = timeRange.split('-');
    if (timeParts.length == 2) {
      final endParts = timeParts.last.trim().split(':');
      if (endParts.length == 2) {
        final endHour = int.tryParse(endParts[0]);
        final endMin = int.tryParse(endParts[1]);
        if (endHour != null && endMin != null) {
          final examEnd = DateTime(
            dateParsed.year,
            dateParsed.month,
            dateParsed.day,
            endHour,
            endMin,
          );
          return now.isAfter(examEnd);
        }
      }
    }
    return now.isAfter(
      DateTime(dateParsed.year, dateParsed.month, dateParsed.day + 1),
    );
  }

  /// 距离考试日期的自然日差；日期不可解析时返回 null。
  int? daysUntil(DateTime now) {
    final dateParsed = DateTime.tryParse(date);
    if (dateParsed == null) return null;
    final today = DateTime.utc(now.year, now.month, now.day);
    final examDay = DateTime.utc(
      dateParsed.year,
      dateParsed.month,
      dateParsed.day,
    );
    return examDay.difference(today).inDays;
  }
}

/// 只识别明确把完成教务任务与查询考表关联起来的拦截提示。
bool hasExamPlanPrerequisite(String body) {
  final text = body
      .replaceAll(
        RegExp(
          r'<!--.*?-->|<(script|style)\b[^>]*>.*?</\1\s*>',
          caseSensitive: false,
          dotAll: true,
        ),
        '',
      )
      .replaceAll(RegExp(r'<[^>]*>|&nbsp;|\s'), '');
  return RegExp(
    r'(?:先|未)完成[^。！？；]{0,24}(?:安全知识测试|答题|问卷|评教)'
    r'[^。！？；]{0,24}(?:再|才可|才能|方可|无法|不能|不可)(?:查看|查询)(?:考表|考试安排)',
  ).hasMatch(text);
}

/// 用正则从教务考表 HTML 中提取考试卡片信息（复用自 Bugaoshan）。
List<ExamInfo> parseExamCardsHtml(String html) {
  final cards = <ExamInfo>[];
  final blocks = RegExp(
    r'<div class="widget-box widget-color-\w+(?: collapsed)?">(.*?)'
    r'</div>\s*</div>\s*</div>\s*</div>',
    dotAll: true,
  ).allMatches(html);

  for (final block in blocks) {
    final blockText = block.group(1)!;

    String? firstMatch(RegExp re) => re.firstMatch(blockText)?.group(1)?.trim();

    final courseName =
        firstMatch(
          RegExp(
            r'<h5 class="widget-title smaller">\s*(.*?)\s*</h5>',
            dotAll: true,
          ),
        )?.replaceAll(RegExp(r'\s*（已结束）'), '').trim() ??
        '未知';
    final weekNum = firstMatch(RegExp(r'(\d+)周')) ?? '';
    final date = firstMatch(RegExp(r'(\d{4}-\d{2}-\d{2})\s*&nbsp;')) ?? '未知';
    final weekday = firstMatch(RegExp(r'(星期[一二三四五六日])')) ?? '未知';
    final timeRange =
        firstMatch(RegExp(r'&nbsp;(\d{2}:\d{2}-\d{2}:\d{2})')) ?? '未知';
    final locationRaw = firstMatch(RegExp(r'地点:&nbsp;(.+?)</br>')) ?? '未知';
    final location = locationRaw.replaceAll('&nbsp;', ' ').trim();
    final seatNumber = firstMatch(RegExp(r'座位号:&nbsp;(\d+)')) ?? '未知';
    final ticketNumber = firstMatch(RegExp(r'准考证号:&nbsp;(.*?)</br>')) ?? '';
    final tip = firstMatch(RegExp(r'考试提示信息：&nbsp;(.*?)</span>')) ?? '无';

    cards.add(
      ExamInfo(
        courseName: courseName,
        week: weekNum.isNotEmpty ? '第 $weekNum 周' : '未知',
        date: date,
        weekday: weekday,
        timeRange: timeRange,
        location: location,
        seatNumber: seatNumber,
        ticketNumber: ticketNumber,
        tip: tip,
      ),
    );
  }

  return cards;
}
