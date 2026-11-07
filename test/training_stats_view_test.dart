import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/core/theme/app_theme.dart';
import 'package:powerlifting_tracker/features/journal/training_stats_view.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';
import 'package:powerlifting_tracker/features/workout/workout_log.dart';

void main() {
  late LocalDatabase database;

  setUp(() {
    database = LocalDatabase.inMemory();
  });

  tearDown(() {
    database.close();
  });

  Widget app() {
    return ProviderScope(
      overrides: [databaseProvider.overrideWithValue(database)],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: TrainingStatsView()),
      ),
    );
  }

  testWidgets('a single completed workout renders value cards', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    _seedWorkout(
      database,
      exercises: [
        _exercise(
          type: LiftType.squat,
          sets: [
            const PerformedSet(
              planned: PlannedSet(weightKg: 100, reps: 5, rpe: 8),
              actualWeightKg: 100,
              actualReps: 5,
              actualRpe: 8,
              status: SetStatus.completed,
            ),
          ],
        ),
      ],
    );

    final captureKey = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: captureKey, child: app()));
    await tester.pumpAndSettle();
    await _capture(tester, captureKey, 'stats-single-point-390x844.png');

    expect(find.text('深蹲训练容量'), findsOneWidget);
    expect(find.text('深蹲预估极限'), findsOneWidget);
    expect(find.textContaining('目前只有一次完成记录'), findsNWidgets(2));
    expect(find.textContaining('统计口径'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a lift without records shows an actionable empty state', (
    tester,
  ) async {
    _seedWorkout(
      database,
      exercises: [
        _exercise(
          type: LiftType.squat,
          sets: [
            const PerformedSet(
              planned: PlannedSet(weightKg: 100, reps: 5, rpe: 8),
              actualWeightKg: 100,
              actualReps: 5,
              actualRpe: 8,
              status: SetStatus.completed,
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('卧推'));
    await tester.pumpAndSettle();

    expect(find.text('这项动作还没有可统计的训练数据'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _seedWorkout(
  LocalDatabase database, {
  required List<PerformedExercise> exercises,
}) {
  final now = DateTime.now();
  final workout = WorkoutLog(
    id: 'workout-stats-view',
    planId: 'plan',
    sessionId: 'session-stats-view',
    date: now,
    status: WorkoutStatus.completed,
    startedAt: now.toUtc(),
    completedAt: now.toUtc(),
    exercises: exercises,
  );
  database.putRecord(
    id: workout.id,
    kind: 'workout_log',
    payload: workout.toJson(),
  );
}

PerformedExercise _exercise({
  required LiftType type,
  required List<PerformedSet> sets,
}) {
  return PerformedExercise(
    id: '${type.name}-stats',
    name: type.label,
    type: type,
    sets: sets,
  );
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
