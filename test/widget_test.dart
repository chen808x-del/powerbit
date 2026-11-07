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
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';
import 'package:powerlifting_tracker/features/profile/user_profile.dart';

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

    expect(find.text('powerbit'), findsOneWidget);
    expect(find.text('还没有训练计划'), findsOneWidget);
    expect(find.text('制定计划'), findsOneWidget);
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
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '今日深蹲训练');
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();
    expect(find.text('今日深蹲训练'), findsOneWidget);

    await tester.tap(find.text('深蹲'));
    await tester.pumpAndSettle();
    await _captureWidget(tester, captureKey, 'workout-metrics-390x844.png');

    final rpeField = tester.widget<DropdownButton<double>>(
      find
          .byWidgetPredicate((widget) => widget is DropdownButton<double>)
          .first,
    );
    expect(rpeField.value, 8);
    expect(rpeField.items!.first.value, 5);
    expect(rpeField.items!.last.value, 10);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('深蹲'));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate((widget) => widget is DropdownButton<double>),
      findsNothing,
    );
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
    expect(weightRect.height, 70);
    expect(repsRect.height, 70);
    expect(rpeRect.height, 70);
    expect(weightRect.width, closeTo(repsRect.width, 0.1));
    expect(repsRect.width, closeTo(rpeRect.width, 0.1));
    expect(weightRect.top, repsRect.top);
    expect(repsRect.top, rpeRect.top);
    expect(tester.widget<SizedBox>(weightField).child, isA<Container>());
    expect(tester.widget<SizedBox>(repsField).child, isA<Container>());
    expect(tester.widget<SizedBox>(rpeFieldSurface).child, isA<Container>());

    final metricLabels = [
      find.descendant(of: weightField, matching: find.text('kg')),
      find.descendant(of: repsField, matching: find.text('次')),
      find.descendant(of: rpeFieldSurface, matching: find.text('RPE')),
    ];
    for (var index = 0; index < metricLabels.length; index++) {
      final labelRect = tester.getRect(metricLabels[index]);
      final fieldRect = [weightRect, repsRect, rpeRect][index];
      expect(labelRect.center.dx, closeTo(fieldRect.center.dx, 0.1));
      expect(labelRect.top, closeTo(weightRect.top + 6, 0.1));
    }
    final valueTops = [
      find.byKey(const ValueKey('weight-value-0')),
      find.byKey(const ValueKey('reps-value-0')),
      find.byKey(const ValueKey('rpe-value-0')),
    ].map((finder) => tester.getRect(finder)).toList();
    expect(valueTops.map((rect) => rect.top).toSet(), hasLength(1));
    expect(valueTops.every((rect) => rect.height == 34), isTrue);
    for (var index = 0; index < valueTops.length; index++) {
      final fieldRect = [weightRect, repsRect, rpeRect][index];
      expect(valueTops[index].center.dx, closeTo(fieldRect.center.dx, 0.1));
    }

    await tester.tap(find.byKey(const ValueKey('weight-input-0')));
    await tester.enterText(find.byKey(const ValueKey('weight-input-0')), '105');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tapAt(const Offset(12, 100));
    await tester.pumpAndSettle();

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
    expect(find.byIcon(Icons.undo), findsOneWidget);
    await tester.tap(find.byIcon(Icons.undo));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    await tester.tap(find.text('最小化'));
    await tester.pumpAndSettle();
    expect(find.text('训练进行中'), findsOneWidget);
    await tester.tap(find.text('返回训练'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('深蹲'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('结束训练'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('中等'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('否'));
    await tester.pumpAndSettle();

    final completed = database.getRecord('workout_today-session')!;
    expect(completed.payload['status'], 'completed');
    expect(completed.payload['feeling'], 'medium');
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
