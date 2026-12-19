import 'package:flutter_test/flutter_test.dart';

import 'package:feiyang_pet/toolbox/text_micro_tools.dart';

void main() {
  group('TextMicroTools', () {
    test('analyze counts Chinese, English words, chars, and lines', () {
      final stats = TextMicroTools.analyze('你好 world\nFeiyang 123');
      expect(stats.chineseChars, 2);
      expect(stats.englishWords, 3);
      expect(stats.lines, 2);
      expect(stats.totalChars, 20);
    });

    test('formatJson formats valid JSON and reports syntax errors', () {
      final ok = TextMicroTools.formatJson('{"a":1,"b":[2,3]}');
      expect(ok.ok, isTrue);
      expect(ok.output, contains('\n'));

      final bad = TextMicroTools.formatJson('{invalid}');
      expect(bad.ok, isFalse);
    });

    test('unixToLocalString handles seconds and milliseconds', () {
      final sec = TextMicroTools.unixToLocalString('1700000000');
      expect(sec.ok, isTrue);
      expect(sec.output, contains('秒级'));

      final ms = TextMicroTools.unixToLocalString('1700000000000');
      expect(ms.ok, isTrue);
      expect(ms.output, contains('毫秒级'));
    });

    test('convertRadix converts between hex and binary', () {
      final res = TextMicroTools.convertRadix(
        'FF',
        fromRadix: 16,
        toRadix: 2,
      );
      expect(res.ok, isTrue);
      expect(res.output, '11111111');
    });
  });
}
