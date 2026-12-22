import 'package:flutter_test/flutter_test.dart';

import 'package:feiyang_pet/mascot/mascot_config.dart';
import 'package:feiyang_pet/mascot/mascot_lines.dart';

void main() {
  test('冷面与元气台词都不为空', () {
    expect(MascotLines.pageLines(MascotSlot.home, MascotTone.cold), isNotEmpty);
    expect(
      MascotLines.pageLines(MascotSlot.home, MascotTone.lively),
      isNotEmpty,
    );
  });

  test('关闭说话时不返回台词', () {
    expect(MascotLines.pageLines(MascotSlot.home, MascotTone.silent), isEmpty);
    expect(MascotLines.randomTap(MascotTone.silent), isNull);
  });
}
