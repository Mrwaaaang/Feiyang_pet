import 'dart:typed_data';

import 'package:feiyang_pet/chat/image_converter.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _ftyp(String brand) {
  final bytes = <int>[0, 0, 0, 24, ...'ftyp'.codeUnits, ...brand.codeUnits, ...List<int>.filled(8, 0)];
  return Uint8List.fromList(bytes);
}

void main() {
  test('识别 HEIC/HEIF 扩展名与 ftyp 品牌，普通图片不误判', () {
    expect(isHeicImageBytes(_ftyp('heic'), name: 'IMG_0001.HEIC'), isTrue);
    expect(isHeicImageBytes(_ftyp('heix'), name: 'photo.bin'), isTrue);
    expect(isHeicImageBytes(_ftyp('mif1'), name: 'IMG_0002'), isTrue);
    expect(isHeicImageBytes(Uint8List.fromList('not an image'.codeUnits), name: 'x.jpeg'), isFalse);
    expect(isHeicImageBytes(_ftyp('jp2 '), name: 'x.jpg'), isFalse);
    expect(isHeicImageBytes(Uint8List.fromList(<int>[]), name: 'photo.heif'), isTrue);
  });
}
