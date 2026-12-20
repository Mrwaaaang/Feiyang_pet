import 'dart:async';

import 'package:feiyang_pet/fy/fy.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('FyButton 在点击后进入 busy 再恢复时不会残留悬停/按下高亮', (tester) async {
    final completer = Completer<void>();
    var busy = false;
    late StateSetter setOuter;
    await tester.pumpWidget(
      MaterialApp(
        theme: FyTheme.dark(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setOuter = setState;
              return Center(
                child: FyButton(
                  '测试按钮',
                  busy: busy,
                  onPressed: () {
                    setState(() => busy = true);
                    completer.future.whenComplete(() {
                      setState(() => busy = false);
                    });
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('测试按钮'), findsOneWidget);

    final center = tester.getCenter(find.byType(FyButton));
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('测试按钮'), findsNWidgets(2));

    await tester.tapAt(center);
    await tester.pump();
    expect(busy, isTrue);
    // 松开鼠标并把指针移开，模拟异步按钮在 busy 完成后恢复。
    await gesture.moveTo(const Offset(5, 5));
    await tester.pump(const Duration(milliseconds: 400));
    completer.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(busy, isFalse);
    expect(find.text('测试按钮'), findsOneWidget);
    setOuter(() {});
  });

  testWidgets('FyButton 点击后变为禁用时立即释放高亮，重新启用后不高亮', (tester) async {
    var enabled = true;
    late StateSetter setOuter;
    await tester.pumpWidget(
      MaterialApp(
        theme: FyTheme.dark(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setOuter = setState;
              return Center(
                child: FyButton(
                  '禁用测试',
                  onPressed: enabled
                      ? () => setState(() => enabled = false)
                      : null,
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    final center = tester.getCenter(find.byType(FyButton));
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(center);
    await tester.pump();
    expect(enabled, isFalse);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('禁用测试'), findsOneWidget);
    await gesture.moveTo(const Offset(5, 5));
    setOuter(() => enabled = true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(enabled, isTrue);
    expect(find.text('禁用测试'), findsOneWidget);
  });
}
