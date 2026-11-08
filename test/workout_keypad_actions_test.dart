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
import 'package:powerlifting_tracker/features/plan/plan_day_editor_page.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';
import 'package:powerlifting_tracker/features/workout/workout_keypad.dart';
import 'package:powerlifting_tracker/features/workout/workout_page.dart';

void main() {
  late LocalDatabase database;

  setUp(() => database = LocalDatabase.inMemory());
  tearDown(() => database.close());

  Widget app(Widget home, {GlobalKey? captureKey}) {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
        secretStoreProvider.overrideWithValue(MemorySecretStore()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: RepaintBoundary(key: captureKey, child: home),
      ),
    );
  }

  TrainingPlan planWith(DateTime date) {
    final now = DateTime.now().toUtc();
    return TrainingPlan(
      id: 'keypad-plan',
      name: '键位计划',
      status: TrainingPlanStatus.active,
      weeks: 4,
      startDate: date,
      scheduleMode: PlanScheduleMode.interval,
      trainingDaysPerWeek: 1,
      trainingWeekdays: const {},
      deloadEvery: null,
      cycleSummary: '',
      createdAt: now,
      updatedAt: now,
      sessions: [
        PlanSession(
          id: 'keypad-session',
          week: 1,
          date: date,
          isDeload: false,
          exercises: const [
            PlanExercise(
              id: 'keypad-squat',
              name: '深蹲',
              type: LiftType.squat,
              sets: [
                PlannedSet(weightKg: 100, reps: 5, rpe: 8),
                PlannedSet(weightKg: 100, reps: 5, rpe: 8),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Future<void> openToday(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final plan = planWith(DateTime.now());
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.toJson(),
    );
    await tester.pumpWidget(
      app(const WorkoutPage(sessionId: 'keypad-session')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('深蹲'));
    await tester.pumpAndSettle();
  }

  Future<void> openKeypad(WidgetTester tester, String field) async {
    await tester.tap(find.byKey(ValueKey('$field-field-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('workout-keypad')), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
  }

  Future<void> tapKey(WidgetTester tester, String label) async {
    final keypad = find.byKey(const ValueKey('workout-keypad'));
    await tester.tap(find.descendant(of: keypad, matching: find.text(label)));
    await tester.pumpAndSettle();
  }

  testWidgets('a warm-up set is marked 热 and stays out of the set count', (
    tester,
  ) async {
    await openToday(tester);
    await openKeypad(tester, 'weight');
    await tapKey(tester, '热身组');
    expect(find.text('热'), findsOneWidget);
    await tapKey(tester, '收起');

    await tester.tap(find.byIcon(Icons.check).first);
    await tester.pumpAndSettle();
    expect(find.text('已完成 0 / 1 组'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('递减组 adds child rows and 加一组 copies them with the set', (
    tester,
  ) async {
    await openToday(tester);
    await openKeypad(tester, 'weight');
    await tapKey(tester, '递减组');
    await tapKey(tester, '递减组');
    await tapKey(tester, '收起');

    expect(find.byKey(const ValueKey('drop-row-0-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('drop-row-0-1')), findsOneWidget);

    await openKeypad(tester, 'weight');
    await tapKey(tester, '加一组');
    await tapKey(tester, '收起');

    expect(find.byKey(const ValueKey('workout-set-row-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('drop-row-1-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('drop-row-1-1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('一键改 copies weight, reps and RPE to the neighbour set', (
    tester,
  ) async {
    await openToday(tester);
    await openKeypad(tester, 'weight');
    for (final digit in ['7', '5']) {
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('workout-keypad')),
          matching: find.text(digit),
        ),
      );
      await tester.pump();
    }
    await tapKey(tester, '收起');
    expect(find.text('75'), findsOneWidget);

    await openKeypad(tester, 'weight');
    await tapKey(tester, '一键改 ↓');
    await tapKey(tester, '收起');
    await tester.tap(find.byIcon(Icons.check).first);
    await tester.pumpAndSettle();

    final record = database.getRecord('workout_keypad-session');
    expect(record, isNotNull);
    final exercises = record!.payload['exercises'] as List;
    final sets = (exercises.first as Map)['sets'] as List;
    expect((sets[1] as Map)['actualWeightKg'], 75);
    expect(tester.takeException(), isNull);
  });

  testWidgets('kg/lbs switches the label and stores the value in kilograms', (
    tester,
  ) async {
    await openToday(tester);
    await openKeypad(tester, 'weight');
    expect(find.text('kg'), findsWidgets);
    await tapKey(tester, 'kg/lbs');
    expect(find.text('lb'), findsWidgets);
    for (final digit in ['2', '2', '5']) {
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('workout-keypad')),
          matching: find.text(digit),
        ),
      );
      await tester.pump();
    }
    await tapKey(tester, '收起');
    expect(find.text('225'), findsOneWidget);

    expect(database.getSetting('weight_unit'), 'lb');
    await tester.tap(find.byIcon(Icons.check).first);
    await tester.pumpAndSettle();
    final exercises =
        database.getRecord('workout_keypad-session')!.payload['exercises']
            as List;
    final sets = (exercises.first as Map)['sets'] as List;
    expect((sets[0] as Map)['actualWeightKg'], closeTo(102.06, 0.01));
    expect(weightToKilograms(225, WeightUnit.lb), closeTo(102.06, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a past workout offers 返回 instead of 完成', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final plan = planWith(DateTime.now().subtract(const Duration(days: 3)));
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.toJson(),
    );
    await tester.pumpWidget(
      app(const WorkoutPage(sessionId: 'keypad-session')),
    );
    await tester.pumpAndSettle();

    expect(find.text('返回'), findsOneWidget);
    expect(find.text('完成'), findsNothing);
    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the rest ring enlarges and dismissing it keeps the timer', (
    tester,
  ) async {
    await openToday(tester);
    await tester.tap(find.byIcon(Icons.check).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rest-timer-surface')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rest-timer-surface')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rest-timer-overlay')), findsOneWidget);
    expect(find.text('点空白处收起，计时继续'), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rest-timer-overlay')), findsNothing);
    expect(find.byKey(const ValueKey('rest-timer-surface')), findsOneWidget);
    expect(find.text('组间休息'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the system back key closes the keypad before leaving', (
    tester,
  ) async {
    await openToday(tester);
    await openKeypad(tester, 'weight');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('workout-keypad')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the plan editor uses the app keypad for set values', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final plan = planWith(DateTime.now().add(const Duration(days: 2)));
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.toJson(),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          secretStoreProvider.overrideWithValue(MemorySecretStore()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: PlanDayEditorPage(
            plan: plan,
            sessionId: plan.sessions.first.id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('weight-keypad-squat-0')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('weight-keypad-squat-0')));
    await tester.pumpAndSettle();
    expect(find.byType(NumericKeypad), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(
      find.descendant(of: find.byType(NumericKeypad), matching: find.text('9')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('numeric-keypad-done')));
    await tester.pumpAndSettle();
    expect(find.byType(NumericKeypad), findsNothing);
    expect(find.text('9'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('captures the keypad, drop sets and rest overlay', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final captureKey = GlobalKey();
    final plan = planWith(DateTime.now());
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.toJson(),
    );
    await tester.pumpWidget(
      app(
        const WorkoutPage(sessionId: 'keypad-session'),
        captureKey: captureKey,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('深蹲'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('weight-field-0')));
    await tester.pumpAndSettle();
    await _captureWidget(tester, captureKey, 'workout-keypad-390x844.png');

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('workout-keypad')),
        matching: find.text('递减组'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('workout-keypad')),
        matching: find.text('收起'),
      ),
    );
    await tester.pumpAndSettle();
    await _captureWidget(tester, captureKey, 'drop-sets-390x844.png');

    await tester.tap(find.byIcon(Icons.check).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rest-timer-surface')));
    await tester.pumpAndSettle();
    await _captureWidget(tester, captureKey, 'rest-overlay-390x844.png');
    expect(tester.takeException(), isNull);
  });
}

Future<void> _captureWidget(
  WidgetTester tester,
  GlobalKey key,
  String name,
) async {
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
