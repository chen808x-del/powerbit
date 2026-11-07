import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../plan/plan_models.dart';
import '../plan/training_plan.dart';
import '../profile/user_profile.dart';
import 'ai_gateway.dart';
import 'ai_settings.dart';

final planGenerationServiceProvider = Provider<PlanGenerationService>((ref) {
  return PlanGenerationService(
    gateway: ref.watch(aiGatewayProvider),
    configurationController: ref.watch(aiConfigurationProvider.notifier),
    configurationFuture: () => ref.read(aiConfigurationProvider.future),
  );
});

class RpeSuggestion {
  const RpeSuggestion({
    required this.direction,
    required this.suggestedWeightKg,
    required this.message,
  });

  final String direction;
  final double suggestedWeightKg;
  final String message;
}

class PlanGenerationService {
  const PlanGenerationService({
    required this.gateway,
    required this.configurationController,
    required this.configurationFuture,
  });

  final AiGateway gateway;
  final AiConfigurationController configurationController;
  final Future<AiConfigurationState> Function() configurationFuture;

  Future<TrainingPlan> generatePlan({
    required PlanDraft draft,
    required UserProfile profile,
  }) async {
    final config = await _readyConfiguration();
    final apiKey = (await configurationController.loadApiKey())!;
    final schedule = const PlanScheduleGenerator().generate(
      startDate: draft.startDate,
      mode: draft.scheduleMode,
      weeks: draft.weeks,
      trainingDaysPerWeek: draft.trainingDaysPerWeek,
      weekdays: draft.trainingWeekdays,
      deloadEvery: draft.deloadEvery,
    );
    if (schedule.length <= 10) {
      final raw = await _requestPlanJson(
        config: config,
        apiKey: apiKey,
        prompt: _buildPlanPrompt(
          draft,
          profile,
          schedule,
          completeSchedule: schedule,
        ),
      );
      return parseGeneratedPlan(raw, draft, schedule);
    }

    final sessions = <PlanSession>[];
    var planName = '${draft.templateName}训练计划';
    var cycleSummary = '';
    const batchSize = 6;
    final totalBatches = (schedule.length / batchSize).ceil();
    for (var offset = 0; offset < schedule.length; offset += batchSize) {
      final end = (offset + batchSize).clamp(0, schedule.length).toInt();
      final batch = schedule.sublist(offset, end);
      final raw = await _requestPlanJson(
        config: config,
        apiKey: apiKey,
        prompt: _buildPlanPrompt(
          draft,
          profile,
          batch,
          completeSchedule: schedule,
          batchIndex: offset ~/ batchSize,
          totalBatches: totalBatches,
        ),
      );
      final decoded = _decodePlanJson(
        raw,
        expectedSessions: batch.length,
        batchLabel: totalBatches > 1
            ? '第${offset ~/ batchSize + 1}/$totalBatches批'
            : '',
      );
      if (offset == 0) {
        planName = decoded['name'] as String? ?? planName;
        cycleSummary = decoded['cycleSummary'] as String? ?? '';
      }
      sessions.addAll(_parseSessions(decoded['sessions'] as List, batch));
    }
    final now = DateTime.now().toUtc();
    return TrainingPlan(
      id: const Uuid().v4(),
      name: planName,
      status: TrainingPlanStatus.pending,
      weeks: draft.weeks,
      startDate: draft.startDate,
      scheduleMode: draft.scheduleMode,
      trainingDaysPerWeek: draft.trainingDaysPerWeek,
      trainingWeekdays: draft.trainingWeekdays,
      deloadEvery: draft.deloadEvery,
      sessions: sessions,
      cycleSummary: cycleSummary,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<String> _requestPlanJson({
    required AiConfigurationState config,
    required String apiKey,
    required String prompt,
  }) {
    return gateway.complete(
      settings: config.settings,
      apiKey: apiKey,
      messages: [
        {
          'role': 'system',
          'content': '你是一位专业的力量举教练。计划必须严格基于特异性、疲劳管理和刺激-恢复-适应原则，以RPE自动调节。你只返回合法JSON，不包含Markdown代码块。',
        },
        {'role': 'user', 'content': prompt},
      ],
      maxTokens: 32768,
      requireJson: true,
    );
  }

  Future<TrainingPlan> revisePlan({
    required TrainingPlan plan,
    required PlanDraft draft,
    required String request,
  }) async {
    final config = await _readyConfiguration();
    final schedule = plan.sessions
        .map(
          (session) => ScheduledTrainingDay(
            week: session.week,
            date: session.date,
            isDeload: session.isDeload,
          ),
        )
        .toList();
    final prompt =
        '''
下面是当前计划JSON和用户的修改要求。保持相同数量、周次和日期的训练日，返回完整新计划JSON。
修改要求：$request
当前计划：${jsonEncode(plan.toJson())}
输出格式必须与当前计划相同，只返回JSON。
''';
    final raw = await gateway.complete(
      settings: config.settings,
      apiKey: (await configurationController.loadApiKey())!,
      messages: [
        {'role': 'system', 'content': '你是专业力量举教练，只输出合法JSON，不输出Markdown。'},
        {'role': 'user', 'content': prompt},
      ],
      maxTokens: 32768,
      requireJson: true,
    );
    return parseGeneratedPlan(raw, draft, schedule);
  }

  Future<String> explainTemplate({
    required String templateName,
    String description = '',
  }) async {
    final config = await _readyConfiguration();
    return gateway.complete(
      settings: config.settings,
      apiKey: (await configurationController.loadApiKey())!,
      messages: [
        {
          'role': 'system',
          'content': '你是谨慎的力量举教练。说明计划模板的核心结构、强度和恢复特点，不超过300字。',
        },
        {
          'role': 'user',
          'content':
              '请解释计划模板“$templateName”。用户补充说明：${description.isEmpty ? '无' : description}',
        },
      ],
      maxTokens: 700,
    );
  }

  Future<String> parseCustomTemplate({
    required String name,
    required String description,
    required String content,
    List<String> imagePaths = const [],
  }) async {
    final config = await _readyConfiguration();
    final imageParts = <Map<String, dynamic>>[];
    for (final path in imagePaths) {
      final file = File(path);
      if (!await file.exists()) {
        throw AiRequestException('找不到模板图片：$path');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > 10 * 1024 * 1024) {
        throw const AiRequestException('单张模板图片不能超过10MB');
      }
      final extension = path.split('.').last.toLowerCase();
      final mime = switch (extension) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
        _ => 'image/jpeg',
      };
      imageParts.add({
        'type': 'image_url',
        'image_url': {'url': 'data:$mime;base64,${base64Encode(bytes)}'},
      });
    }
    final Object userContent = imageParts.isEmpty
        ? '模板名称：$name\n描述：$description\n模板内容：$content\n请输出理解和通用计划，等待用户确认。'
        : [
            {
              'type': 'text',
              'text':
                  '模板名称：$name\n描述：$description\n模板内容：$content\n请结合图片输出理解和通用计划，等待用户确认。',
            },
            ...imageParts,
          ];
    return gateway.complete(
      settings: config.settings,
      apiKey: (await configurationController.loadApiKey())!,
      messages: [
        {
          'role': 'system',
          'content': '你是专业力量举教练。理解用户提供的自定义模板，概括训练结构，并给出一个遵守该结构的通用周期计划。',
        },
        {'role': 'user', 'content': userContent},
      ],
      maxTokens: 2000,
    );
  }

  Future<RpeSuggestion> suggestLoadAdjustment({
    required String exerciseName,
    required PlannedSet planned,
    required double actualRpe,
  }) async {
    final config = await _readyConfiguration();
    final raw = await gateway.complete(
      settings: config.settings,
      apiKey: (await configurationController.loadApiKey())!,
      messages: [
        {'role': 'system', 'content': '你是力量举教练。只返回JSON，不得自动修改计划。重量单位为kg。'},
        {
          'role': 'user',
          'content':
              '动作$exerciseName，计划${planned.weightKg}kg×${planned.reps}次@RPE${planned.rpe}，实际RPE$actualRpe。'
              '判断太轻松或太困难，并给后续组建议重量。只返回'
              '{"direction":"increase|decrease","suggestedWeightKg":105,"message":"简短说明"}。',
        },
      ],
      maxTokens: 300,
    );
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw const AiRequestException('AI 没有返回有效的调整建议');
    }
    final json =
        jsonDecode(raw.substring(start, end + 1)) as Map<String, dynamic>;
    final direction = json['direction'] as String?;
    final weight = (json['suggestedWeightKg'] as num?)?.toDouble();
    if (!const ['increase', 'decrease'].contains(direction) ||
        weight == null ||
        weight < 0) {
      throw const AiRequestException('AI 返回的调整建议无效');
    }
    return RpeSuggestion(
      direction: direction!,
      suggestedWeightKg: weight,
      message: json['message'] as String? ?? '',
    );
  }

  Future<String> reviewCycle({
    required TrainingPlan plan,
    required List<Map<String, dynamic>> workoutSummaries,
  }) async {
    final config = await _readyConfiguration();
    return gateway.complete(
      settings: config.settings,
      apiKey: (await configurationController.loadApiKey())!,
      messages: [
        {
          'role': 'system',
          'content': '你是专业力量举教练。根据实际训练完成情况、RPE和主观感受总结当前阶段，并给出后续建议。不要自动改计划。',
        },
        {
          'role': 'user',
          'content':
              '当前计划：${jsonEncode(plan.toJson())}\n训练记录：${jsonEncode(workoutSummaries)}\n请用中文给出简短复盘、风险提示和下一步建议。',
        },
      ],
      maxTokens: 1800,
    );
  }

  Future<AiConfigurationState> _readyConfiguration() async {
    final config = await configurationFuture();
    if (!config.settings.isConfigured) {
      throw const AiRequestException('请先在“我的 > AI 接入设置”中配置服务');
    }
    if (!config.hasApiKey) {
      throw const AiRequestException('请先填写 API Key');
    }
    return config;
  }

  TrainingPlan parseGeneratedPlan(
    String raw,
    PlanDraft draft,
    List<ScheduledTrainingDay> schedule,
  ) {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw const AiRequestException('AI 没有返回有效的计划JSON');
    }
    Map<String, dynamic> decoded;
    try {
      decoded =
          jsonDecode(raw.substring(start, end + 1)) as Map<String, dynamic>;
    } on Object {
      throw const AiRequestException('AI 返回的计划JSON不完整，请重试');
    }
    final name = decoded['name'] as String? ?? '${draft.templateName}训练计划';
    final summary = decoded['cycleSummary'] as String? ?? '';
    final aiSessions = decoded['sessions'] as List?;
    if (aiSessions == null || aiSessions.length != schedule.length) {
      throw AiRequestException(
        'AI 返回了${aiSessions?.length ?? 0}个训练日，预期${schedule.length}个',
      );
    }
    final now = DateTime.now();
    final sessions = <PlanSession>[];
    for (var index = 0; index < schedule.length; index++) {
      final scheduled = schedule[index];
      final source = aiSessions[index] as Map<String, dynamic>;
      final exerciseList = source['exercises'] as List?;
      if (exerciseList == null || exerciseList.isEmpty) {
        throw AiRequestException('第${scheduled.week}周训练日缺少动作');
      }
      final exercises = <PlanExercise>[];
      for (
        var exerciseIndex = 0;
        exerciseIndex < exerciseList.length;
        exerciseIndex++
      ) {
        final item = exerciseList[exerciseIndex] as Map<String, dynamic>;
        final setList = item['sets'] as List?;
        if (setList == null || setList.isEmpty) {
          throw AiRequestException('动作“${item['name']}”缺少组数据');
        }
        exercises.add(
          PlanExercise(
            id: const Uuid().v4(),
            name: item['name'] as String,
            type: LiftTypeJson.fromString(
              item['type'] as String? ?? 'accessory',
            ),
            notes: item['notes'] as String? ?? '',
            sets: setList.map((set) {
              final data = set as Map<String, dynamic>;
              final weight = (data['weightKg'] as num).toDouble();
              final reps = (data['reps'] as num).toInt();
              final rpe = (data['rpe'] as num).toDouble();
              if (weight < 0 || reps <= 0 || rpe < 1 || rpe > 10) {
                throw const AiRequestException('AI 返回了无效的重量、次数或RPE');
              }
              return PlannedSet(weightKg: weight, reps: reps, rpe: rpe);
            }).toList(),
          ),
        );
      }
      sessions.add(
        PlanSession(
          id: const Uuid().v4(),
          week: scheduled.week,
          date: scheduled.date,
          isDeload: scheduled.isDeload,
          phase: source['phase'] as String? ?? '',
          isLocked: !scheduled.date.isAfter(
            DateTime(now.year, now.month, now.day),
          ),
          exercises: exercises,
        ),
      );
    }
    final nowIso = now.toUtc();
    return TrainingPlan(
      id: const Uuid().v4(),
      name: name,
      status: TrainingPlanStatus.pending,
      weeks: draft.weeks,
      startDate: draft.startDate,
      scheduleMode: draft.scheduleMode,
      trainingDaysPerWeek: draft.trainingDaysPerWeek,
      trainingWeekdays: draft.trainingWeekdays,
      deloadEvery: draft.deloadEvery,
      sessions: sessions,
      cycleSummary: summary,
      createdAt: nowIso,
      updatedAt: nowIso,
    );
  }

  Map<String, dynamic> _decodePlanJson(
    String raw, {
    required int expectedSessions,
    required String batchLabel,
  }) {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw AiRequestException('$batchLabel AI 没有返回有效的计划JSON，请重试或更换模型');
    }
    Map<String, dynamic> decoded;
    try {
      decoded =
          jsonDecode(raw.substring(start, end + 1)) as Map<String, dynamic>;
    } on Object {
      throw AiRequestException('$batchLabel AI 返回的计划JSON不完整，请重试');
    }
    final sessions = decoded['sessions'] as List?;
    if (sessions == null || sessions.length != expectedSessions) {
      throw AiRequestException(
        '$batchLabel AI 返回了${sessions?.length ?? 0}个训练日，预期$expectedSessions个',
      );
    }
    return decoded;
  }

  List<PlanSession> _parseSessions(
    List aiSessions,
    List<ScheduledTrainingDay> schedule,
  ) {
    final now = DateTime.now();
    final sessions = <PlanSession>[];
    for (var index = 0; index < schedule.length; index++) {
      final scheduled = schedule[index];
      final source = aiSessions[index] as Map<String, dynamic>;
      final exerciseList = source['exercises'] as List?;
      if (exerciseList == null || exerciseList.isEmpty) {
        throw AiRequestException('第${scheduled.week}周训练日缺少动作');
      }
      final exercises = <PlanExercise>[];
      for (final rawExercise in exerciseList) {
        if (rawExercise is! Map<String, dynamic>) {
          throw const AiRequestException('AI 返回的动作格式无效');
        }
        final item = rawExercise;
        final setList = item['sets'] as List?;
        if (setList == null || setList.isEmpty) {
          throw AiRequestException('动作“${item['name']}”缺少组数据');
        }
        exercises.add(
          PlanExercise(
            id: const Uuid().v4(),
            name: item['name'] as String? ?? '未命名动作',
            type: LiftTypeJson.fromString(
              item['type'] as String? ?? 'accessory',
            ),
            notes: item['notes'] as String? ?? '',
            sets: setList.map((rawSet) {
              if (rawSet is! Map<String, dynamic>) {
                throw const AiRequestException('AI 返回的组数据格式无效');
              }
              final weight = (rawSet['weightKg'] as num?)?.toDouble();
              final reps = (rawSet['reps'] as num?)?.toInt();
              final rpe = (rawSet['rpe'] as num?)?.toDouble();
              if (weight == null ||
                  weight < 0 ||
                  reps == null ||
                  reps <= 0 ||
                  rpe == null ||
                  rpe < 1 ||
                  rpe > 10) {
                throw const AiRequestException('AI 返回了无效的重量、次数或RPE');
              }
              return PlannedSet(weightKg: weight, reps: reps, rpe: rpe);
            }).toList(),
          ),
        );
      }
      sessions.add(
        PlanSession(
          id: const Uuid().v4(),
          week: scheduled.week,
          date: scheduled.date,
          isDeload: scheduled.isDeload,
          phase: source['phase'] as String? ?? '',
          isLocked: !scheduled.date.isAfter(
            DateTime(now.year, now.month, now.day),
          ),
          exercises: exercises,
        ),
      );
    }
    return sessions;
  }

  String _buildPlanPrompt(
    PlanDraft draft,
    UserProfile profile,
    List<ScheduledTrainingDay> schedule, {
    required List<ScheduledTrainingDay> completeSchedule,
    int? batchIndex,
    int? totalBatches,
  }) {
    final targets = schedule
        .asMap()
        .entries
        .map(
          (entry) =>
              '${entry.key + 1}. 第${entry.value.week}周 ${entry.value.date.toIso8601String().substring(0, 10)}${entry.value.isDeload ? '（减载）' : ''}',
        )
        .join('\n');
    final batchDescription = totalBatches == null || totalBatches <= 1
        ? '生成完整计划。'
        : '完整计划共${completeSchedule.length}个训练日。本次生成第${batchIndex! + 1}/$totalBatches批，共${schedule.length}个训练日。';
    return '''
根据以下信息生成完整力量举计划。
$batchDescription
个人：${profile.gender}，${profile.age}岁，身高${profile.heightCm}cm，体重${profile.weightKg}kg。
任务：周期${draft.cycles.join('、')}；回归期${draft.includeRegression ? '是' : '否'}；${draft.weeks}周；减载${draft.deloadEvery == null ? '不安排' : '每${draft.deloadEvery}周'}。
最好成绩：深蹲${jsonEncode(draft.squat.toJson())}；卧推${jsonEncode(draft.bench.toJson())}；硬拉${jsonEncode(draft.deadlift.toJson())}。
卡点：深蹲${draft.squatStickingPoint}${_detail(draft, 'squat')}；卧推${draft.benchStickingPoint}${_detail(draft, 'bench')}；硬拉${draft.deadliftStickingPoint}${_detail(draft, 'deadlift')}。
伤病：${draft.injuries.isEmpty ? '无' : draft.injuries.map((item) => '${item.area}:${item.description}').join('；')}。
当前状态：停训${draft.stoppedTraining ? draft.stopTrainingDuration : '否'}；近期受伤${draft.recentInjury ? '${draft.recentInjuryTime}，${draft.recentInjuryFeeling}，${draft.recentInjuryDescription}' : '否'}；近2周比赛${draft.competedRecently ? '是' : '否'}。
条件：每周${draft.trainingDaysPerWeek}练；每次${draft.sessionMinutes >= 120 ? '90分钟以上' : '${draft.sessionMinutes}分钟'}；睡眠${draft.sleep}；压力${draft.stress}。
模板：${draft.templateName}。
本次必须按以下训练日顺序输出，共${schedule.length}个：
$targets
只返回如下结构JSON：
{"name":"计划名称","cycleSummary":"周期说明","sessions":[{"phase":"阶段","exercises":[{"name":"深蹲","type":"squat|bench|deadlift|accessory","notes":"","sets":[{"weightKg":100,"reps":5,"rpe":8}]}]}]}
sessions数组长度必须严格等于${schedule.length}，并按上面顺序一一对应。每组正式训练都要给出重量、次数和RPE。不要输出Markdown。
''';
  }

  String _detail(PlanDraft draft, String lift) {
    final value = draft.stickingPointDetails[lift];
    return value == null || value.isEmpty ? '' : '（$value）';
  }
}
