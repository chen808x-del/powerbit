import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/core/theme/app_theme.dart';
import 'package:powerlifting_tracker/features/journal/journal_detail_page.dart';
import 'package:powerlifting_tracker/features/journal/journal_page.dart';
import 'package:powerlifting_tracker/features/workout/workout_log.dart';

void main() {
  late LocalDatabase database;

  setUp(() {
    database = LocalDatabase.inMemory();
  });

  tearDown(() {
    database.close();
  });

  Widget app(Widget home) {
    return ProviderScope(
      overrides: [databaseProvider.overrideWithValue(database)],
      child: MaterialApp(theme: AppTheme.light, home: home),
    );
  }

  testWidgets('empty journal day offers adding a blank workout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final captureKey = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: captureKey,
        child: app(const Scaffold(body: JournalPage())),
      ),
    );
    await tester.pumpAndSettle();
    await _capture(tester, captureKey, 'journal-390x844.png');

    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.mainAxisExtent, 76);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();

    expect(find.text('当日没有进行训练'), findsOneWidget);
    expect(find.text('添加训练'), findsOneWidget);

    await tester.tap(find.text('添加训练'));
    await tester.pumpAndSettle();

    expect(find.textContaining('今天还没有动作'), findsOneWidget);
    final records = database.listByKind('workout_log');
    expect(records, hasLength(1));
    expect(records.single.id, startsWith('custom_workout_'));
  });

  testWidgets('journal detail deletes one workout and keeps the day', (
    tester,
  ) async {
    final now = DateTime.now();
    final workout = WorkoutLog(
      id: 'workout_delete-me',
      planId: 'plan',
      sessionId: 'session-delete-me',
      date: now,
      status: WorkoutStatus.completed,
      startedAt: now.toUtc(),
      completedAt: now.toUtc(),
      exercises: const [],
    );
    database.putRecord(
      id: workout.id,
      kind: 'workout_log',
      payload: workout.toJson(),
    );

    await tester.pumpWidget(app(const Scaffold(body: Text('journal-home'))));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('journal-home'))).push(
      MaterialPageRoute<void>(
        builder: (context) =>
            JournalDetailPage(date: now, workoutId: workout.id),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('训练日操作'));
    await tester.pumpAndSettle();
    expect(find.text('删除本次训练'), findsOneWidget);
    await tester.tap(find.text('删除本次训练'));
    await tester.pumpAndSettle();
    expect(find.text('删除本次训练？'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(database.getRecord(workout.id), isNull);
    expect(database.listByKind('workout_log'), isEmpty);
    expect(find.text('journal-home'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory('build/test-artifacts');
    await directory.create(recursive: true);
    await File('${directory.path}${Platform.pathSeparator}$name')
        .writeAsBytes(data!.buffer.asUint8List());
  });
}
