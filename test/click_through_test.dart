import 'package:flutter_test/flutter_test.dart';

import 'package:feiyang_pet/core/click_through.dart';

void main() {
  const layered = 0x00080000;
  const transparent = 0x00000020;
  const otherStyle = 0x00000008;

  test('恢复鼠标事件时保留 layered style 并清除点击穿透', () {
    final style = ClickThrough.updatedExtendedStyle(
      layered | transparent | otherStyle,
      false,
    );

    expect(style & layered, layered);
    expect(style & transparent, 0);
    expect(style & otherStyle, otherStyle);
  });

  test('普通交互状态不强制添加 layered style', () {
    final style = ClickThrough.updatedExtendedStyle(otherStyle, false);

    expect(style & layered, 0);
    expect(style & transparent, 0);
    expect(style & otherStyle, otherStyle);
  });

  test('关闭桌宠透明样式时保留其它扩展样式', () {
    final style = ClickThrough.withoutTransparencyStyles(
      layered | transparent | otherStyle,
    );

    expect(style & layered, 0);
    expect(style & transparent, 0);
    expect(style & otherStyle, otherStyle);
  });

  test('开启点击穿透时同时启用 layered 与 transparent style', () {
    final style = ClickThrough.updatedExtendedStyle(otherStyle, true);

    expect(style & layered, layered);
    expect(style & transparent, transparent);
    expect(style & otherStyle, otherStyle);
  });
}
