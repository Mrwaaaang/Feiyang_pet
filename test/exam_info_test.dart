import 'package:feiyang_pet/schedule/exam_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses exam cards from zhjw HTML', () {
    const sampleHtml = '''
<div class="widget-box widget-color-blue">
  <div class="widget-header">
    <h5 class="widget-title smaller">
      软件测试 （已结束）
    </h5>
  </div>
  <div class="widget-body">
    <div class="widget-main">
      <div>19周 2027-01-05 &nbsp;星期二 &nbsp;09:00-11:00</div>
      <div>地点:&nbsp;江安&nbsp;一教A211</br>座位号:&nbsp;23</br>准考证号:&nbsp;2026001</br><span>考试提示信息：&nbsp;携带学生证</span></div>
    </div>
  </div>
</div>
''';

    final exams = parseExamCardsHtml(sampleHtml);
    expect(exams, hasLength(1));
    final exam = exams.single;
    expect(exam.courseName, '软件测试');
    expect(exam.week, '第 19 周');
    expect(exam.date, '2027-01-05');
    expect(exam.weekday, '星期二');
    expect(exam.timeRange, '09:00-11:00');
    expect(exam.location, '江安 一教A211');
    expect(exam.seatNumber, '23');
    expect(exam.ticketNumber, '2026001');
    expect(exam.tip, '携带学生证');

    final roundTrip = ExamInfo.fromJson(exam.toJson());
    expect(roundTrip.courseName, exam.courseName);
    expect(roundTrip.location, exam.location);
    expect(exam.isPastAt(DateTime(2027, 1, 5, 11, 1)), isTrue);
    expect(exam.isPastAt(DateTime(2027, 1, 5, 10, 0)), isFalse);
    expect(exam.daysUntil(DateTime(2027, 1, 1)), 4);
  });

  test('detects exam plan prerequisite messages', () {
    expect(
      hasExamPlanPrerequisite('<p>请先完成评教，再查看考表。</p>'),
      isTrue,
    );
    expect(
      hasExamPlanPrerequisite('<div>暂无考试安排</div>'),
      isFalse,
    );
  });
}
