import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/format/weight_unit.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/core/storage/secret_store.dart';
import 'package:powerlifting_tracker/core/theme/app_theme.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';
import 'package:powerlifting_tracker/features/workout/workout_correction_page.dart';
import 'package:powerlifting_tracker/features/workout/workout_keypad.dart';
import 'package:powerlifting_tracker/features/workout/workout_log.dart';

void main() {
  late LocalDatabase database;

  setUp(() => database = LocalDatabase.inMemory());
  tearDown(() => database.close());

  WorkoutLog workoutOn(DateTime date, {List<PerformedSet>? sets}) {
    return WorkoutLog(
      id: 'workout_correction',
      planId: 'plan',
      sessionId: 'session',
      date: date,
      status: WorkoutStatus.inProgress,
      startedAt: DateTime.now().toUtc(),
      exercises: [
        PerformedExercise(
          id: 'squat',
          name: '深蹲',
          type: LiftType.squat,
          sets:
              sets ??
              const [
                PerformedSet(
                  planned: PlannedSet(weightKg: 100, reps: 5, rpe: 8),
                ),
                PerformedSet(
                  planned: PlannedSet(weightKg: 100, reps: 5, rpe: 8),
                ),
              ],
        ),
      ],
    );
  }

  Future<void> openPage(WidgetTester tester, WorkoutLog workout) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          secretStoreProvider.overrideWithValue(MemorySecretStore()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: WorkoutCorrectionPage(
            workout: workout,
            planExerciseNames: const ['深蹲'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  WorkoutLog saved() {
    final record = database.getRecord('workout_correction')!;
    return WorkoutLog.fromJson(record.payload);
  }

  testWidgets('adds a set by copying the last one', (tester) async {
    await openPage(tester, workoutOn(DateTime.now()));
    expect(find.text('第2组'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('correction-add-set')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('correction-delete-set-1')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('correction-save')));
    await tester.pumpAndSettle();
    expect(saved().exercises.first.sets.length, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ticking a working set starts the rest countdown', (
    tester,
  ) async {
    await openPage(tester, workoutOn(DateTime.now()));
    expect(find.byKey(const ValueKey('correction-rest-bubble')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('correction-toggle-0')));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('correction-rest-bubble')),
      findsOneWidget,
    );
    // The workout's exercise carries the plan's default 180 s rest.
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('correction-rest-clock')))
          .data,
      '03:00',
    );

    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('correction-rest-clock')))
          .data,
      '02:58',
    );

    await tester.tap(find.byKey(const ValueKey('correction-rest-bubble')));
    await tester.pump();
    expect(find.byKey(const ValueKey('correction-rest-bubble')), findsNothing);

    // Un-ticking never starts a countdown.
    await tester.tap(find.byKey(const ValueKey('correction-toggle-0')));
    await tester.pump();
    expect(find.byKey(const ValueKey('correction-rest-bubble')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a warm-up set does not start the rest countdown', (
    tester,
  ) async {
    await openPage(
      tester,
      workoutOn(
        DateTime.now(),
        sets: const [
          PerformedSet(
            planned: PlannedSet(weightKg: 60, reps: 8, rpe: 8),
            isWarmup: true,
          ),
        ],
      ),
    );

    await tester.tap(find.byKey(const ValueKey('correction-toggle-0')));
    await tester.pump();
    expect(find.byKey(const ValueKey('correction-rest-bubble')), findsNothing);
  });

  testWidgets('ticks a set and saves it', (tester) async {
    await openPage(tester, workoutOn(DateTime.now()));

    await tester.tap(find.byKey(const ValueKey('correction-toggle-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('correction-save')));
    await tester.pumpAndSettle();

    expect(saved().exercises.first.sets.first.status, SetStatus.completed);
  });

  testWidgets('types a value on the app keypad, not the phone keyboard', (
    tester,
  ) async {
    await openPage(tester, workoutOn(DateTime.now()));

    await tester.tap(find.text('100').first);
    await tester.pumpAndSettle();
    expect(find.byType(NumericKeypad), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);

    final keypad = find.byType(NumericKeypad);
    await tester.tap(find.descendant(of: keypad, matching: find.text('1')));
    await tester.tap(find.descendant(of: keypad, matching: find.text('2')));
    await tester.tap(find.descendant(of: keypad, matching: find.text('0')));
    await tester.pumpAndSettle();
    // The typed digits stay visible in the active cell.
    expect(
      find.descendant(of: keypad, matching: find.text('收起')),
      findsOneWidget,
    );
    expect(find.text('120'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('numeric-keypad-done')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('correction-save')));
    await tester.pumpAndSettle();

    expect(saved().exercises.first.sets.first.actualWeightKg, 120);
    expect(find.byType(NumericKeypad), findsNothing);
  });

  testWidgets('deleting the last set removes the exercise', (tester) async {
    await openPage(
      tester,
      workoutOn(
        DateTime.now(),
        sets: const [
          PerformedSet(planned: PlannedSet(weightKg: 80, reps: 3, rpe: 7)),
        ],
      ),
    );

    await tester.tap(find.byKey(const ValueKey('correction-delete-set-0')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('correction-toggle-0')), findsNothing);
    expect(find.text('还没有动作，点下方按钮添加。'), findsOneWidget);
  });

  testWidgets('a future day keeps the tick grey and shows the notice', (
    tester,
  ) async {
    await openPage(
      tester,
      workoutOn(DateTime.now().add(const Duration(days: 2))),
    );

    await tester.tap(find.byKey(const ValueKey('correction-toggle-0')));
    await tester.pumpAndSettle();

    expect(find.text('训练还没开始哦，不能完成'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsNothing);
  });

  testWidgets('adds a common exercise with a fresh un-ticked set', (
    tester,
  ) async {
    await openPage(tester, workoutOn(DateTime.now()));

    await tester.tap(find.byKey(const ValueKey('correction-add-exercise')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('exercise-option-卧推')));
    await tester.pumpAndSettle();

    expect(find.text('卧推'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    await tester.dragUntilVisible(
      find.byKey(const ValueKey('correction-save')),
      find.byType(ListView),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('correction-save')));
    await tester.pumpAndSettle();
    final exercises = saved().exercises;
    expect(exercises.length, 2);
    expect(exercises.last.name, '卧推');
    expect(exercises.last.sets.single.status, SetStatus.pending);
    expect(exercises.last.sets.single.planned.weightKg, 20);
    expect(exercises.last.sets.single.planned.reps, 8);
    expect(exercises.last.sets.single.planned.rpe, 8);
  });

  testWidgets('notes only turn into a field after tapping the pencil', (
    tester,
  ) async {
    await openPage(tester, workoutOn(DateTime.now()));
    expect(find.byKey(const ValueKey('correction-notes-field')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('correction-notes-summary')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('correction-notes-field')),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('correction-notes-field')),
      '腰带',
    );
    await tester.tap(find.byKey(const ValueKey('correction-notes-done')));
    await tester.pumpAndSettle();
    expect(find.text('腰带'), findsOneWidget);
    expect(find.byKey(const ValueKey('correction-notes-field')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('correction-save')));
    await tester.pumpAndSettle();
    expect(saved().exercises.first.notes, '腰带');
  });

  testWidgets('captures the correction page', (tester) async {
    final captureKey = GlobalKey();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          secretStoreProvider.overrideWithValue(MemorySecretStore()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: RepaintBoundary(
            key: captureKey,
            child: WorkoutCorrectionPage(
              workout: workoutOn(DateTime.now()),
              planExerciseNames: const ['深蹲'],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _capture(tester, captureKey, 'correction-390x844.png');

    await tester.tap(find.text('100').first);
    await tester.pumpAndSettle();
    await _capture(tester, captureKey, 'correction-keypad-390x844.png');
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows pounds when the unit preference is pounds', (
    tester,
  ) async {
    database.setSetting('weight_unit', WeightUnit.lb.name);
    await openPage(tester, workoutOn(DateTime.now()));

    // 100 kg shown in pounds.
    expect(find.text('220.5'), findsNWidgets(2));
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
