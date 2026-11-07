import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/theme/app_theme.dart';

void main() {
  testWidgets('dialog cancel and confirm buttons have equal large hit areas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('测试弹窗'),
                      content: const Text('按钮尺寸应保持一致。'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('确认'),
                        ),
                      ],
                    ),
                  );
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    final cancel = tester.getSize(find.widgetWithText(TextButton, '取消'));
    final confirm = tester.getSize(find.widgetWithText(FilledButton, '确认'));

    expect(cancel.width, confirm.width);
    expect(cancel.height, confirm.height);
    expect(cancel.height, greaterThanOrEqualTo(48));
  });
}
