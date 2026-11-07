import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/core/theme/app_theme.dart';
import 'package:powerlifting_tracker/features/journal/body_parts.dart';
import 'package:powerlifting_tracker/features/journal/journal_detail_page.dart';
import 'package:powerlifting_tracker/features/journal/journal_page.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';
import 'package:powerlifting_tracker/features/workout/workout_log.dart';
import 'package:powerlifting_tracker/features/workout/workout_repository.dart';

void main() {
  test('counts completed volume only and maps primary lifts to body parts', () {
    final workout = _workout(
      exercises: [
        _exercise(
          name: '深蹲',
          type: LiftType.squat,
          sets: [
            _set(100, 5, 8, status: SetStatus.completed),
            _set(180, 5, 9, status: SetStatus.skipped),
            _set(220, 5, 10),
          ],
        ),
        _exercise(
          name: '杠铃卧推',
          type: LiftType.bench,
          sets: [_set(80, 5, 8, status: SetStatus.completed)],
        ),
        _exercise(
          name: '传统硬拉',
          type: LiftType.deadlift,
          sets: [
            PerformedSet(
              planned: const PlannedSet(weightKg: 180, reps: 3, rpe: 9),
            ),
          ],
        ),
      ],
    );

    expect(workoutVolume(workout), 900);
    expect(exerciseVolume(workout.exercises.first), 500);
    expect(BodyParts.forWorkout(workout), ['腿', '胸', '背']);
    expect(BodyParts.forExercise('绳索二头弯举', LiftType.accessory), '二头');
    expect(BodyParts.forExercise('窄距卧推', LiftType.accessory), '胸');
  });

  testWidgets('calendar shows completed volume and trained body parts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final database = LocalDatabase.inMemory();
    addTearDown(database.close);
    final today = DateTime.now();
    final workout = _workout(
      date: today,
      exercises: [
        _exercise(
          name: '深蹲',
          type: LiftType.squat,
          sets: [
            _set(100, 5, 8, status: SetStatus.completed),
            _set(200, 5, 9, status: SetStatus.skipped),
          ],
        ),
      ],
    );
    database.putRecord(
      id: workout.id,
      kind: WorkoutRepository.recordKind,
      payload: workout.toJson(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: JournalPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dayKey = '${today.year}-${today.month}-${today.day}';
    expect(find.byKey(ValueKey('calendar-volume-$dayKey')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(ValueKey('calendar-volume-$dayKey')),
        matching: find.text('500'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(ValueKey('calendar-part-$dayKey-腿')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'workout detail excludes skipped and unfinished sets from volume',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final database = LocalDatabase.inMemory();
      addTearDown(database.close);
      final date = DateTime.now();
      final workout = _workout(
        date: date,
        elapsedSeconds: 5580,
        exercises: [
          _exercise(
            name: '深蹲',
            type: LiftType.squat,
            sets: [
              _set(100, 5, 8, status: SetStatus.completed),
              _set(180, 5, 9, status: SetStatus.skipped),
              _set(220, 5, 10),
            ],
          ),
        ],
      );
      database.putRecord(
        id: workout.id,
        kind: WorkoutRepository.recordKind,
        payload: workout.toJson(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(database)],
          child: MaterialApp(
            theme: AppTheme.light,
            home: JournalDetailPage(date: date, workoutId: workout.id),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('500 kg'), findsOneWidget);
      expect(find.text('完成容量 · 1小时33分钟'), findsOneWidget);
      expect(find.text('腿'), findsOneWidget);
      expect(find.text('500 容量'), findsOneWidget);
      expect(find.textContaining('100 kg × 5 次 · RPE 8'), findsOneWidget);
      expect(find.text('跳过本组'), findsOneWidget);
      expect(find.textContaining('220 kg × 5 次 · RPE 10'), findsOneWidget);
      expect(find.textContaining('1500'), findsNothing);
      expect(find.text('编辑训练记录'), findsNothing);
      await tester.tap(find.byTooltip('训练日操作'));
      await tester.pumpAndSettle();
      expect(find.text('编辑'), findsOneWidget);
      expect(find.text('复制到某日'), findsOneWidget);
      await tester.tap(find.text('复制到某日'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('选择'));
      await tester.pumpAndSettle();
      expect(find.text('覆盖当天计划'), findsOneWidget);
      expect(find.text('新增一练'), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('unstarted plan day shows every set as a separate row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final database = LocalDatabase.inMemory();
    addTearDown(database.close);
    final date = DateTime(2026, 11, 14);
    final now = DateTime.now().toUtc();
    final session = PlanSession(
      id: 'planned-session',
      week: 1,
      date: date,
      isDeload: false,
      exercises: const [
        PlanExercise(
          id: 'planned-squat',
          name: '深蹲',
          type: LiftType.squat,
          notes: '低杆，主项531波65/75/85%，最后一组保留1-2次余力',
          sets: [
            PlannedSet(weightKg: 82.5, reps: 3, rpe: 6),
            PlannedSet(weightKg: 94.5, reps: 3, rpe: 7),
            PlannedSet(weightKg: 106, reps: 3, rpe: 8),
          ],
        ),
        PlanExercise(
          id: 'planned-plank',
          name: '平板支撑',
          type: LiftType.accessory,
          sets: [
            PlannedSet(weightKg: 0, reps: 50, rpe: 7),
            PlannedSet(weightKg: 0, reps: 50, rpe: 7),
          ],
        ),
      ],
    );
    final plan = TrainingPlan(
      id: 'planned-plan',
      name: '测试计划',
      status: TrainingPlanStatus.active,
      weeks: 4,
      startDate: date,
      scheduleMode: PlanScheduleMode.weekdays,
      trainingDaysPerWeek: 1,
      trainingWeekdays: const {6},
      deloadEvery: null,
      cycleSummary: '',
      createdAt: now,
      updatedAt: now,
      sessions: [session],
    );
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.toJson(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: JournalDetailPage(date: date),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('当日计划'), findsOneWidget);
    expect(find.text('深蹲'), findsOneWidget);
    expect(find.text('平板支撑'), findsOneWidget);
    expect(find.text('0 容量'), findsNWidgets(2));
    expect(find.text('82.5 kg × 3 次 · RPE 6'), findsOneWidget);
    expect(find.text('94.5 kg × 3 次 · RPE 7'), findsOneWidget);
    expect(find.text('106 kg × 3 次 · RPE 8'), findsOneWidget);
    expect(find.text('0 kg × 50 次 · RPE 7'), findsNWidgets(2));
    expect(find.text('低杆，主项531波65/75/85%，最后一组保留1-2次余力'), findsOneWidget);
    expect(find.byKey(const ValueKey('planned-set-planned-squat-0')), findsOne);
    expect(find.byKey(const ValueKey('planned-set-planned-squat-2')), findsOne);
    expect(find.textContaining('82.5kg×3@6 /'), findsNothing);
    await tester.tap(find.byTooltip('训练日操作'));
    await tester.pumpAndSettle();
    expect(find.text('编辑'), findsOneWidget);
    expect(find.text('复制到某日'), findsOneWidget);
    await tester.tap(find.text('复制到某日'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择'));
    await tester.pumpAndSettle();
    expect(find.text('覆盖当天计划'), findsOneWidget);
    expect(find.text('新增一练'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);
    await tester.tap(find.text('新增一练'));
    await tester.pumpAndSettle();
    final copied = database
        .listByKind(WorkoutRepository.recordKind)
        .map((record) => WorkoutLog.fromJson(record.payload))
        .single;
    expect(copied.status, WorkoutStatus.inProgress);
    expect(copied.exercises.first.notes, isEmpty);
    expect(copied.exercises.first.sets.first.status, SetStatus.pending);
    expect(copied.exercises.first.sets.first.actualWeightKg, 82.5);
    final updatedPlan = TrainingPlan.fromJson(
      database.getRecord(plan.id)!.payload,
    );
    expect(updatedPlan.sessions, hasLength(2));
    expect(tester.takeException(), isNull);
  });
}

WorkoutLog _workout({
  DateTime? date,
  required List<PerformedExercise> exercises,
  int elapsedSeconds = 0,
}) {
  final workoutDate = date ?? DateTime(2026, 11, 7);
  return WorkoutLog(
    id: 'journal-workout',
    planId: 'plan',
    sessionId: 'session',
    date: workoutDate,
    status: WorkoutStatus.completed,
    startedAt: workoutDate,
    completedAt: workoutDate.add(const Duration(minutes: 45)),
    elapsedSeconds: elapsedSeconds,
    exercises: exercises,
    feeling: WorkoutFeeling.medium,
  );
}

PerformedExercise _exercise({
  required String name,
  required LiftType type,
  required List<PerformedSet> sets,
}) {
  return PerformedExercise(id: type.name, name: name, type: type, sets: sets);
}

PerformedSet _set(
  double weight,
  int reps,
  double rpe, {
  SetStatus status = SetStatus.pending,
}) {
  return PerformedSet(
    planned: PlannedSet(weightKg: weight, reps: reps, rpe: rpe),
    actualWeightKg: status == SetStatus.completed ? weight : null,
    actualReps: status == SetStatus.completed ? reps : null,
    actualRpe: status == SetStatus.completed ? rpe : null,
    status: status,
  );
}
