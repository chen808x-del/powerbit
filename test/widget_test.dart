import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/app.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/core/storage/secret_store.dart';
import 'package:powerlifting_tracker/core/theme/app_theme.dart';
import 'package:powerlifting_tracker/features/ai/ai_settings.dart';
import 'package:powerlifting_tracker/features/home/home_page.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';
import 'package:powerlifting_tracker/features/profile/user_profile.dart';
import 'package:powerlifting_tracker/features/workout/workout_log.dart';

void main() {
  late LocalDatabase database;

  setUp(() {
    database = LocalDatabase.inMemory();
  });

  tearDown(() {
    database.close();
  });

  Widget testApp({bool aiReady = false}) {
    final memorySecrets = MemorySecretStore();
    if (aiReady) {
      database.putRecord(
        id: AiSettings.recordId,
        kind: AiSettings.recordKind,
        payload: const AiSettings(
          endpoint: 'https://api.deepseek.com/chat/completions',
          model: 'deepseek-flash',
        ).toJson(),
      );
      memorySecrets.value = 'test-api-key';
    }
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
        secretStoreProvider.overrideWithValue(memorySecrets),
      ],
      child: const PowerliftingApp(),
    );
  }

  testWidgets('launches on the home dashboard', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    final now = DateTime.now();
    expect(find.text(_expectedDateLabel(now)), findsOneWidget);
    expect(find.text('powerbit'), findsNothing);
    expect(find.text('还没有训练计划'), findsOneWidget);
    expect(find.text('制定计划'), findsOneWidget);
  });

  testWidgets('home fits a 360x792 phone without scrolling', (tester) async {
    tester.view.physicalSize = const Size(360, 792);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final captureKey = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: captureKey, child: testApp()));
    await tester.pumpAndSettle();

    expect(_homeScrollExtent(tester), 0);
    expect(find.text('快捷入口'), findsOneWidget);
    await _captureWidget(tester, captureKey, 'home-360x792.png');
  });

  testWidgets('home lists every session of the day and can start the second', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 792);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final today = DateTime.now();
    final now = DateTime.now().toUtc();
    final plan = TrainingPlan(
      id: 'double-plan',
      name: '双练计划',
      status: TrainingPlanStatus.active,
      weeks: 4,
      startDate: today,
      scheduleMode: PlanScheduleMode.interval,
      trainingDaysPerWeek: 2,
      trainingWeekdays: const {},
      deloadEvery: null,
      cycleSummary: '',
      createdAt: now,
      updatedAt: now,
      sessions: [
        PlanSession(
          id: 's-squat',
          week: 1,
          date: today,
          isDeload: false,
          exercises: const [
            PlanExercise(
              id: 'e-squat',
              name: '深蹲',
              type: LiftType.squat,
              sets: [PlannedSet(weightKg: 100, reps: 5, rpe: 8)],
            ),
          ],
        ),
        PlanSession(
          id: 's-bench',
          week: 1,
          date: today,
          isDeload: false,
          exercises: const [
            PlanExercise(
              id: 'e-bench',
              name: '卧推',
              type: LiftType.bench,
              sets: [PlannedSet(weightKg: 80, reps: 5, rpe: 8)],
            ),
          ],
        ),
      ],
    );
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.toJson(),
    );
    database.putRecord(
      id: 'workout_s-squat',
      kind: 'workout_log',
      payload: WorkoutLog(
        id: 'workout_s-squat',
        planId: plan.id,
        sessionId: 's-squat',
        date: today,
        status: WorkoutStatus.completed,
        startedAt: now,
        completedAt: now,
        exercises: const [],
        title: '深蹲训练',
      ).toJson(),
    );

    final captureKey = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: captureKey, child: testApp()));
    await tester.pumpAndSettle();

    expect(find.text('今日训练'), findsOneWidget);
    expect(find.text('2 场'), findsOneWidget);
    expect(find.text('深蹲'), findsOneWidget);
    expect(find.text('卧推'), findsOneWidget);
    expect(find.text('查看'), findsOneWidget);
    expect(find.text('开始'), findsOneWidget);
    expect(_homeScrollExtent(tester), 0);
    await _captureWidget(tester, captureKey, 'home-360x792.png');

    await tester.tap(find.text('开始'));
    await tester.pumpAndSettle();
    expect(find.text('已完成 0 / 1 组'), findsOneWidget);
    expect(find.text('卧推'), findsOneWidget);
  });

  testWidgets('home fits one page when today has a planned session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 792);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final today = DateTime.now();
    final now = DateTime.now().toUtc();
    final plan = TrainingPlan(
      id: 'single-plan',
      name: '单场计划',
      status: TrainingPlanStatus.active,
      weeks: 4,
      startDate: today,
      scheduleMode: PlanScheduleMode.interval,
      trainingDaysPerWeek: 1,
      trainingWeekdays: const {},
      deloadEvery: null,
      cycleSummary: '',
      createdAt: now,
      updatedAt: now,
      sessions: [
        PlanSession(
          id: 'single-session',
          week: 1,
          date: today,
          isDeload: false,
          exercises: const [
            PlanExercise(
              id: 'single-squat',
              name: '深蹲',
              type: LiftType.squat,
              sets: [
                PlannedSet(weightKg: 100, reps: 5, rpe: 8),
                PlannedSet(weightKg: 105, reps: 5, rpe: 8.5),
              ],
            ),
            PlanExercise(
              id: 'single-bench',
              name: '停顿卧推',
              type: LiftType.bench,
              sets: [PlannedSet(weightKg: 80, reps: 4, rpe: 8)],
            ),
          ],
        ),
      ],
    );
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.toJson(),
    );

    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    expect(find.text('开始今天训练'), findsOneWidget);
    expect(_homeScrollExtent(tester), 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('navigates through all four primary sections', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.text('计划').last);
    await tester.pumpAndSettle();
    expect(find.text('当前没有执行中的计划'), findsOneWidget);

    await tester.tap(find.text('日志').last);
    await tester.pumpAndSettle();
    expect(find.text('训练日志'), findsNothing);
    expect(find.text('历史'), findsOneWidget);
    expect(find.text('统计'), findsOneWidget);

    await tester.tap(find.text('我的').last);
    await tester.pumpAndSettle();
    expect(find.text('AI 接入设置'), findsOneWidget);
    expect(find.text('完善个人资料'), findsOneWidget);

    await tester.tap(find.text('首页').last);
    await tester.pumpAndSettle();
    expect(find.text('快捷入口'), findsOneWidget);
  });

  testWidgets('primary sections fit a 390 pixel phone viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('navigation-load-rail')), findsOneWidget);
    expect(tester.takeException(), isNull);

    for (final destination in ['计划', '日志', '我的', '首页']) {
      await tester.tap(find.text(destination).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('edits and saves a complete profile', (tester) async {
    database.putRecord(
      id: UserProfile.recordId,
      kind: UserProfile.recordKind,
      payload: UserProfile(
        birthDate: DateTime(1995, 6, 15),
        gender: '男',
        heightCm: 178,
        weightKg: 82,
      ).toJson(),
    );

    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-card')));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, '身高'), '180');
    await tester.tap(find.widgetWithText(FilledButton, '保存资料'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的').last);
    await tester.pumpAndSettle();

    final profileCard = find.byKey(const ValueKey('profile-card'));
    expect(
      find.descendant(of: profileCard, matching: find.text('180')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: profileCard, matching: find.text('cm')),
      findsOneWidget,
    );
    final stored = UserProfile.fromJson(
      database.getRecord(UserProfile.recordId)!.payload,
    );
    expect(stored.heightCm, 180);
  });

  testWidgets('opens the plan wizard and saves a draft after the first step', (
    tester,
  ) async {
    await tester.pumpWidget(testApp(aiReady: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('计划').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '制定计划'));
    await tester.pumpAndSettle();

    expect(find.text('训练需要包含哪些周期？'), findsOneWidget);
    expect(find.text('储备期'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '下一步'));
    await tester.pumpAndSettle();
    expect(find.text('你希望设计几周的训练计划？'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(database.getRecord('current'), isNotNull);
    expect(find.text('快捷入口'), findsOneWidget);
  });

  testWidgets('requires AI configuration before creating a plan', (
    tester,
  ) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('计划').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '制定计划'));
    await tester.pumpAndSettle();

    expect(find.text('请先接入 AI'), findsOneWidget);
    await tester.tap(find.text('去接入 API'));
    await tester.pumpAndSettle();

    expect(find.text('AI 接入设置'), findsOneWidget);
    expect(find.text('服务地址'), findsOneWidget);
  });

  testWidgets('uses checkboxes and bounded dropdowns in plan setup', (
    tester,
  ) async {
    database.putRecord(
      id: UserProfile.recordId,
      kind: UserProfile.recordKind,
      payload: UserProfile(
        birthDate: DateTime(1995, 6, 15),
        gender: '男',
        heightCm: 178,
        weightKg: 82,
      ).toJson(),
    );
    await tester.pumpWidget(testApp(aiReady: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('计划').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '制定计划'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(CheckboxListTile, '包含回归期'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '下一步'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '下一步'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '下一步'));
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) => widget is DropdownButtonFormField<int>,
      ),
      findsWidgets,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is DropdownButtonFormField<double>,
      ),
      findsWidgets,
    );
    await tester.tap(
      find
          .byWidgetPredicate(
            (widget) => widget is DropdownButtonFormField<double>,
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('5.5'), findsWidgets);
    expect(find.text('4.5'), findsNothing);
  });

  testWidgets('shows the active plan and opens its preview', (tester) async {
    final start = DateTime.now().add(const Duration(days: 1));
    final schedule = const PlanScheduleGenerator().generate(
      startDate: start,
      mode: PlanScheduleMode.interval,
      weeks: 4,
      trainingDaysPerWeek: 1,
      weekdays: {},
    );
    final now = DateTime.now().toUtc();
    final plan = TrainingPlan(
      id: 'active-plan',
      name: '四周启动计划',
      status: TrainingPlanStatus.active,
      weeks: 4,
      startDate: start,
      scheduleMode: PlanScheduleMode.interval,
      trainingDaysPerWeek: 1,
      trainingWeekdays: const {},
      deloadEvery: null,
      cycleSummary: '逐步建立训练容量',
      createdAt: now,
      updatedAt: now,
      sessions: [
        for (var index = 0; index < schedule.length; index++)
          PlanSession(
            id: 'active-session-$index',
            week: schedule[index].week,
            date: schedule[index].date,
            isDeload: false,
            exercises: const [
              PlanExercise(
                id: 'active-squat',
                name: '深蹲',
                type: LiftType.squat,
                sets: [PlannedSet(weightKg: 100, reps: 5, rpe: 8)],
              ),
            ],
          ),
      ],
    );
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.toJson(),
    );

    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('计划').last);
    await tester.pumpAndSettle();

    expect(find.text('四周启动计划'), findsOneWidget);
    await tester.tap(find.text('查看完整计划'));
    await tester.pumpAndSettle();
    expect(find.text('计划预览'), findsOneWidget);
    expect(find.text('第1周'), findsOneWidget);
    expect(find.text('深蹲'), findsNothing);
    await tester.tap(find.text('第1周'));
    await tester.pumpAndSettle();
    expect(find.text('深蹲'), findsOneWidget);
  });

  testWidgets('returns to a generated plan draft after confirmation screen', (
    tester,
  ) async {
    final start = DateTime.now().add(const Duration(days: 1));
    final now = DateTime.now().toUtc();
    final candidate = TrainingPlan(
      id: 'candidate-persisted',
      name: '待确认计划',
      status: TrainingPlanStatus.pending,
      weeks: 4,
      startDate: start,
      scheduleMode: PlanScheduleMode.interval,
      trainingDaysPerWeek: 1,
      trainingWeekdays: const {},
      deloadEvery: null,
      cycleSummary: '',
      createdAt: now,
      updatedAt: now,
      sessions: [
        PlanSession(
          id: 'candidate-session',
          week: 1,
          date: start,
          isDeload: false,
          exercises: const [
            PlanExercise(
              id: 'candidate-squat',
              name: '深蹲',
              type: LiftType.squat,
              sets: [PlannedSet(weightKg: 100, reps: 5, rpe: 8)],
            ),
          ],
        ),
      ],
    );
    database.putRecord(
      id: 'candidate_plan',
      kind: 'candidate_plan',
      payload: candidate.toJson(),
    );

    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('计划').last);
    await tester.pumpAndSettle();
    expect(find.text('计划已生成，等待确认'), findsOneWidget);

    await tester.tap(find.text('继续确认计划'));
    await tester.pumpAndSettle();
    expect(find.text('确认训练计划'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(find.text('计划已生成，等待确认'), findsOneWidget);
    expect(database.getRecord('candidate_plan'), isNotNull);
  });

  testWidgets('lists saved plans and opens the switch schedule panel', (
    tester,
  ) async {
    final activePlan = _simplePlan(
      id: 'saved-a',
      name: 'A计划',
      status: TrainingPlanStatus.active,
    );
    final pausedPlan = _simplePlan(
      id: 'saved-b',
      name: 'B计划',
      status: TrainingPlanStatus.paused,
    );
    for (final plan in [activePlan, pausedPlan]) {
      database.putRecord(
        id: plan.id,
        kind: 'training_plan',
        payload: plan.toJson(),
      );
    }

    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('计划').last);
    await tester.pumpAndSettle();

    expect(find.text('计划库'), findsOneWidget);
    expect(find.text('B计划'), findsOneWidget);
    await tester.ensureVisible(find.text('切换到此计划'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('切换到此计划'));
    await tester.pumpAndSettle();

    expect(find.text('开始执行计划'), findsOneWidget);
    expect(find.text('从第几周开始执行'), findsOneWidget);
    expect(find.text('开始执行日期'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('计划库'), findsOneWidget);
  });

  testWidgets('starts today workout and saves a completed set', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final today = DateTime.now();
    final session = PlanSession(
      id: 'today-session',
      week: 1,
      date: today,
      isDeload: false,
      exercises: const [
        PlanExercise(
          id: 'today-squat',
          name: '深蹲',
          type: LiftType.squat,
          sets: [PlannedSet(weightKg: 100, reps: 5, rpe: 8)],
        ),
      ],
    );
    final now = DateTime.now().toUtc();
    final plan = TrainingPlan(
      id: 'today-plan',
      name: '今日计划',
      status: TrainingPlanStatus.active,
      weeks: 4,
      startDate: today,
      scheduleMode: PlanScheduleMode.interval,
      trainingDaysPerWeek: 1,
      trainingWeekdays: const {},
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

    final captureKey = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: captureKey, child: testApp()));
    await tester.pumpAndSettle();
    expect(find.text('开始今天训练'), findsOneWidget);

    await tester.tap(find.text('开始今天训练'));
    await tester.pumpAndSettle();
    expect(find.text('深蹲'), findsOneWidget);
    expect(find.text('组间休息'), findsNothing);
    await _captureWidget(tester, captureKey, 'workout-overview-390x844.png');
    expect(find.byType(TextField), findsNothing);
    expect(find.byKey(const ValueKey('workout-keypad')), findsNothing);

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '今日深蹲训练');
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();
    expect(find.text('今日深蹲训练'), findsOneWidget);

    await tester.tap(find.text('深蹲'));
    await tester.pumpAndSettle();
    await _captureWidget(tester, captureKey, 'workout-metrics-390x844.png');
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('深蹲'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('weight-field-0')), findsNothing);
    await tester.tap(find.text('深蹲'));
    await tester.pumpAndSettle();

    expect(
      database.getRecord('workout_today-session')!.payload['timerRunningSince'],
      isNull,
    );
    final weightField = find.byKey(const ValueKey('weight-field-0'));
    final repsField = find.byKey(const ValueKey('reps-field-0'));
    final rpeFieldSurface = find.byKey(const ValueKey('rpe-field-0'));

    final weightRect = tester.getRect(weightField);
    final repsRect = tester.getRect(repsField);
    final rpeRect = tester.getRect(rpeFieldSurface);
    expect(weightRect.height, 62);
    expect(repsRect.height, 62);
    expect(rpeRect.height, 62);
    expect(weightRect.width, closeTo(repsRect.width, 0.1));
    expect(repsRect.width, closeTo(rpeRect.width, 0.1));
    expect(weightRect.top, repsRect.top);
    expect(repsRect.top, rpeRect.top);

    final metricLabels = [
      find.descendant(of: weightField, matching: find.text('kg')),
      find.descendant(of: repsField, matching: find.text('次')),
      find.descendant(of: rpeFieldSurface, matching: find.text('RPE')),
    ];
    final labelTops = <double>[];
    for (var index = 0; index < metricLabels.length; index++) {
      final labelRect = tester.getRect(metricLabels[index]);
      final fieldRect = [weightRect, repsRect, rpeRect][index];
      expect(labelRect.center.dx, closeTo(fieldRect.center.dx, 0.1));
      labelTops.add(labelRect.top);
    }
    expect(labelTops.toSet(), hasLength(1));

    final valueSlots = [
      find.byKey(const ValueKey('weight-value-0')),
      find.byKey(const ValueKey('reps-value-0')),
      find.byKey(const ValueKey('rpe-value-0')),
    ].map((finder) => tester.getRect(finder)).toList();
    expect(valueSlots.map((rect) => rect.top).toSet(), hasLength(1));
    expect(valueSlots.map((rect) => rect.height).toSet(), hasLength(1));
    expect(valueSlots.first.height, greaterThanOrEqualTo(24));
    for (var index = 0; index < valueSlots.length; index++) {
      final fieldRect = [weightRect, repsRect, rpeRect][index];
      expect(valueSlots[index].center.dx, closeTo(fieldRect.center.dx, 0.1));
    }

    final valueTexts = [
      find.text('100'),
      find.text('5'),
      find.text('8'),
    ].map((finder) => tester.getRect(finder)).toList();
    expect(
      valueTexts.map((rect) => rect.center.dy).toSet(),
      hasLength(1),
      reason: 'kg、次、RPE 数值必须共用同一条基线',
    );

    await tester.tap(rpeFieldSurface);
    await tester.pumpAndSettle();
    expect(find.text('选择 RPE'), findsOneWidget);
    await tester.tap(find.text('8.5'));
    await tester.pumpAndSettle();
    expect(find.text('8.5'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('weight-field-0')));
    await tester.pumpAndSettle();
    final keypad = find.byKey(const ValueKey('workout-keypad'));
    expect(keypad, findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    for (final digit in ['1', '0', '5']) {
      await tester.tap(find.descendant(of: keypad, matching: find.text(digit)));
      await tester.pump();
    }
    await tester.tap(find.descendant(of: keypad, matching: find.text('收起')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('workout-keypad')), findsNothing);
    expect(find.text('105'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);

    // Notes stay out of the way until the pencil is tapped.
    expect(find.byKey(const ValueKey('exercise-notes-field')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('exercise-notes-edit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exercise-notes-field')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('exercise-notes-field')),
      '节奏 3-1-1',
    );
    await tester.tap(find.byKey(const ValueKey('exercise-notes-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exercise-notes-field')), findsNothing);
    expect(find.text('节奏 3-1-1'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    final record = database.getRecord('workout_today-session');
    expect(record, isNotNull);
    expect(record!.payload['exercises'], isA<List>());
    expect(record.payload['timerRunningSince'], isNotNull);
    expect(find.text('组间休息'), findsOneWidget);
    final completedRow = tester.widget<Container>(
      find.byKey(const ValueKey('workout-set-row-0')),
    );
    expect(
      (completedRow.decoration! as BoxDecoration).color,
      AppColors.plateGreen,
    );
    final restSurface = tester.getSize(
      find.byKey(const ValueKey('rest-timer-surface')),
    );
    expect(restSurface.width, 70);
    expect(restSurface.height, 70);
    expect(
      tester
          .widget<Material>(find.byKey(const ValueKey('rest-timer-surface')))
          .color,
      AppColors.surface,
    );
    await _captureWidget(
      tester,
      captureKey,
      'workout-metrics-completed-390x844.png',
    );

    await tester.tap(find.byIcon(Icons.pause));
    await tester.pumpAndSettle();
    expect(
      database.getRecord('workout_today-session')!.payload['timerRunningSince'],
      isNull,
    );
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check), findsOneWidget);

    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    await tester.tap(find.text('跳过本组'));
    await tester.pumpAndSettle();

    final skippedRow = tester.widget<Container>(
      find.byKey(const ValueKey('workout-set-row-0')),
    );
    expect(
      (skippedRow.decoration! as BoxDecoration).color,
      isNot(AppColors.plateGreen),
    );
    expect(find.byIcon(Icons.undo), findsOneWidget);
    await tester.tap(find.byIcon(Icons.undo));
    await tester.pumpAndSettle();
    expect(
      (tester
                  .widget<Container>(
                    find.byKey(const ValueKey('workout-set-row-0')),
                  )
                  .decoration!
              as BoxDecoration)
          .color,
      isNot(AppColors.plateGreen),
    );
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();
    final restoredRow = tester.widget<Container>(
      find.byKey(const ValueKey('workout-set-row-0')),
    );
    expect(
      (restoredRow.decoration! as BoxDecoration).color,
      AppColors.plateGreen,
    );

    await tester.tap(find.text('最小化'));
    await tester.pumpAndSettle();

    expect(_homeSegmentColors(tester), [AppColors.plateGreen]);
    expect(find.text('今日已完成'), findsOneWidget);

    await tester.tap(find.text('查看训练记录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('深蹲'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await tester.tap(find.text('结束训练'));
    await tester.pumpAndSettle();

    expect(find.text('完成训练？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '完成训练'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('中等'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('否'));
    await tester.pumpAndSettle();

    final completed = database.getRecord('workout_today-session')!;
    expect(completed.payload['status'], 'completed');
    expect(completed.payload['feeling'], 'medium');
  });

  testWidgets('the header offers 完成 today and asks before finishing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final today = DateTime.now();
    final now = DateTime.now().toUtc();
    final plan = TrainingPlan(
      id: 'finish-plan',
      name: '完成训练计划',
      status: TrainingPlanStatus.active,
      weeks: 4,
      startDate: today,
      scheduleMode: PlanScheduleMode.interval,
      trainingDaysPerWeek: 1,
      trainingWeekdays: const {},
      deloadEvery: null,
      cycleSummary: '',
      createdAt: now,
      updatedAt: now,
      sessions: [
        PlanSession(
          id: 'finish-session',
          week: 1,
          date: today,
          isDeload: false,
          exercises: const [
            PlanExercise(
              id: 'finish-squat',
              name: '深蹲',
              type: LiftType.squat,
              sets: [PlannedSet(weightKg: 100, reps: 5, rpe: 8)],
            ),
          ],
        ),
      ],
    );
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.toJson(),
    );

    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始今天训练'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilledButton, '完成'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '返回'), findsNothing);
    expect(find.text('最小化'), findsOneWidget);
    expect(find.text('加动作'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '完成'));
    await tester.pumpAndSettle();
    expect(find.text('完成训练？'), findsOneWidget);
    expect(find.textContaining('还有 1 个组未完成'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, '完成'), findsOneWidget);
    expect(
      database.getRecord('workout_finish-session')!.payload['status'],
      'inProgress',
    );

    await tester.tap(find.text('最小化'));
    await tester.pumpAndSettle();

    expect(find.text('训练进行中'), findsOneWidget);
    await tester.tap(find.text('返回训练'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, '完成'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '完成训练'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('中等'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('否'));
    await tester.pumpAndSettle();

    expect(
      database.getRecord('workout_finish-session')!.payload['status'],
      'completed',
    );
    expect(find.text('今日已完成'), findsOneWidget);
  });

  testWidgets('the plan tab leads with one status headline', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final plan = _simplePlan(
      id: 'lead-plan',
      name: '标题测试计划',
      status: TrainingPlanStatus.active,
    );
    final paused = _simplePlan(
      id: 'paused-plan',
      name: '暂停计划',
      status: TrainingPlanStatus.paused,
    );
    for (final item in [plan, paused]) {
      database.putRecord(
        id: item.id,
        kind: 'training_plan',
        payload: item.toJson(),
      );
    }

    final captureKey = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: captureKey, child: testApp()));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('计划'),
      ),
    );
    await tester.pumpAndSettle();

    final headline = tester.widget<Text>(find.text('正在执行的训练计划'));
    final library = tester.widget<Text>(find.text('计划库'));
    expect(headline.style?.fontWeight, FontWeight.w800);
    expect(headline.style?.fontSize, library.style?.fontSize);
    expect(headline.style?.fontWeight, library.style?.fontWeight);
    expect(headline.style?.color, library.style?.color);
    expect(tester.takeException(), isNull);
    await _captureWidget(tester, captureKey, 'plan-390x844.png');
  });

  testWidgets('the plan card shows finished training as a percentage', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final plan = _simplePlan(
      id: 'progress-plan',
      name: '进度计划',
      status: TrainingPlanStatus.active,
    );
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.toJson(),
    );
    // One finished day and one record created ahead of its date: only the
    // finished one may count towards the progress bar.
    final startedAt = DateTime.now().toUtc();
    for (final entry in [
      (plan.sessions.first, WorkoutStatus.completed, DateTime.now()),
      (plan.sessions[1], WorkoutStatus.inProgress, plan.sessions[1].date),
    ]) {
      database.putRecord(
        id: 'workout_${entry.$1.id}',
        kind: 'workout_log',
        payload: WorkoutLog(
          id: 'workout_${entry.$1.id}',
          planId: plan.id,
          sessionId: entry.$1.id,
          date: entry.$3,
          status: entry.$2,
          startedAt: startedAt,
          exercises: const [],
        ).toJson(),
      );
    }

    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('计划'),
      ),
    );
    await tester.pumpAndSettle();

    final total = plan.sessions.length;
    final percent = (100 / total).round();
    expect(find.text('$percent% · 已完成 1 / 共 $total 次训练'), findsOneWidget);
    expect(find.byKey(const ValueKey('plan-progress-bar')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the plan name can be renamed from its pencil', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final plan = _simplePlan(
      id: 'rename-plan',
      name: '旧计划名',
      status: TrainingPlanStatus.active,
    );
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.toJson(),
    );

    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('计划'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('旧计划名'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('plan-rename-button')));
    await tester.pumpAndSettle();
    expect(find.text('修改计划名称'), findsOneWidget);
    final field = find.byKey(const ValueKey('plan-rename-field'));
    expect(tester.widget<TextField>(field).controller?.text, '旧计划名');

    await tester.enterText(field, '新计划名');
    await tester.tap(find.byKey(const ValueKey('plan-rename-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('新计划名'), findsWidgets);
    expect(find.text('旧计划名'), findsNothing);
    final stored = database.getRecord('rename-plan')!.payload;
    expect(stored['name'], '新计划名');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the plan rename dialog refuses an empty name', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final plan = _simplePlan(
      id: 'rename-empty-plan',
      name: '保持原名',
      status: TrainingPlanStatus.active,
    );
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.toJson(),
    );

    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('计划'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('plan-rename-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('plan-rename-field')),
      '   ',
    );
    await tester.tap(find.byKey(const ValueKey('plan-rename-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('计划名称不能为空'), findsOneWidget);
    expect(database.getRecord('rename-empty-plan')!.payload['name'], '保持原名');
  });

  testWidgets(
    'a blank workout on a rest day minimizes without a blank screen',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(testApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('日志'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('20'));
      await tester.pumpAndSettle();
      expect(find.text('当日没有进行训练'), findsOneWidget);

      await tester.tap(find.text('添加训练'));
      await tester.pumpAndSettle();
      expect(find.textContaining('今天还没有动作'), findsOneWidget);

      await tester.tap(find.text('最小化'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('快捷入口'), findsOneWidget);
      expect(find.text('2026年11月'), findsNothing);
      final records = database.listByKind('workout_log');
      expect(records, hasLength(1));
      expect(records.single.id, startsWith('custom_workout_'));
    },
  );

  testWidgets('a blank workout on a rest day returns to the journal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('日志'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加训练'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, '返回'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('2026年11月'), findsOneWidget);
    expect(database.listByKind('workout_log'), hasLength(1));
  });

  testWidgets('the profile page switches the weight unit and stores it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('我的'),
      ),
    );
    await tester.pumpAndSettle();

    final switchFinder = find.byKey(const ValueKey('weight-unit-switch'));
    await tester.scrollUntilVisible(
      switchFinder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(database.getSetting('weight_unit'), isNot('lb'));
    await tester.tap(
      find.descendant(of: switchFinder, matching: find.text('lb')),
    );
    await tester.pumpAndSettle();

    expect(database.getSetting('weight_unit'), 'lb');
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

/// Colours of the home card's per-set segments, in order.
List<Color> _homeSegmentColors(WidgetTester tester) {
  final track = find.byKey(const ValueKey('home-set-segments'));
  return tester
      .widgetList<Container>(
        find.descendant(of: track, matching: find.byType(Container)),
      )
      .map((cell) => (cell.decoration! as BoxDecoration).color!)
      .toList();
}

double _homeScrollExtent(WidgetTester tester) {
  final scrollable = find.descendant(
    of: find.byType(HomePage),
    matching: find.byType(Scrollable),
  );
  return tester
      .state<ScrollableState>(scrollable.first)
      .position
      .maxScrollExtent;
}

const _weekdayLabels = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];

String _expectedDateLabel(DateTime value) =>
    '${value.month}月${value.day}日 ${_weekdayLabels[value.weekday - 1]}';

TrainingPlan _simplePlan({
  required String id,
  required String name,
  required TrainingPlanStatus status,
}) {
  final start = DateTime.now().add(const Duration(days: 1));
  final now = DateTime.now().toUtc();
  final sessions = [
    for (final day in const PlanScheduleGenerator().generate(
      startDate: DateTime(2026, 11, 2),
      mode: PlanScheduleMode.interval,
      weeks: 4,
      trainingDaysPerWeek: 1,
      weekdays: {},
    ))
      PlanSession(
        id: '$id-${day.week}',
        week: day.week,
        date: start.add(Duration(days: (day.week - 1) * 7)),
        isDeload: false,
        exercises: const [
          PlanExercise(
            id: 'squat',
            name: '深蹲',
            type: LiftType.squat,
            sets: [PlannedSet(weightKg: 100, reps: 5, rpe: 8)],
          ),
        ],
      ),
  ];
  return TrainingPlan(
    id: id,
    name: name,
    status: status,
    weeks: 4,
    startDate: start,
    scheduleMode: PlanScheduleMode.interval,
    trainingDaysPerWeek: 1,
    trainingWeekdays: const {},
    deloadEvery: null,
    cycleSummary: '',
    createdAt: now,
    updatedAt: now,
    sessions: sessions,
  );
}
