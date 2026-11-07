import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:uuid/uuid.dart';

import '../plan/plan_models.dart';
import '../plan/training_plan.dart';
import 'ai_gateway.dart';
import 'ai_settings.dart';
import 'clarification_models.dart';

final aiClarificationServiceProvider = Provider<AiClarificationService>((ref) {
  return AiClarificationService(ref);
});

class AiTokenBudgets {
  static const clarification = 8192;
  static const templateParsing = 16384;
  static const planGeneration = 32768;
}

class PlanRevisionResult {
  const PlanRevisionResult({
    required this.plan,
    required this.summary,
    required this.changedSessionIds,
  });

  final TrainingPlan plan;
  final String summary;
  final Set<String> changedSessionIds;
}

class AiClarificationService {
  const AiClarificationService(this.ref);

  final Ref ref;

  Future<ClarificationRound> askTemplateQuestions({
    required String name,
    required String description,
    required String content,
    required List<String> imagePaths,
    required ClarificationSession session,
    String correction = '',
  }) async {
    final prompt =
        '''
你在协助用户导入一份力量举训练模板。先理解模板，不要生成最终计划。
模板名称：$name
模板描述：${description.isEmpty ? '无' : description}
用户文字/表格内容：
${content.isEmpty ? '无' : content}

已确认问答：
${session.promptTranscript.isEmpty ? '暂无' : session.promptTranscript}

用户对上一轮总结的修正：
${correction.isEmpty ? '无' : correction}

只提出会影响模板理解的关键问题。一次最多提出10个问题，尽量少问；若信息已经足够，questions返回空数组。
问题类型只能是 yes_no、single、multiple、text。为选择题提供2-6个清晰选项。
返回JSON：
{"analysis":"简短分析","questions":[{"id":"q1","question":"问题","type":"yes_no|single|multiple|text","options":["选项"]}]}
不要生成训练计划，不要输出Markdown。
''';
    final imageParts = await _encodedImageParts(imagePaths);
    final contentParts = <Map<String, dynamic>>[
      {'type': 'text', 'text': prompt},
      ...imageParts,
    ];
    return _completeQuestions(
      messages: [
        {'role': 'system', 'content': '你是谨慎的力量举教练，只返回规定结构的JSON。'},
        {'role': 'user', 'content': contentParts},
      ],
      maxTokens: AiTokenBudgets.clarification,
    );
  }

  Future<ClarificationRound> askPlanRevisionQuestions({
    required TrainingPlan plan,
    required PlanDraft draft,
    required String request,
    required ClarificationSession session,
    String correction = '',
  }) async {
    final prompt =
        '''
你在分析用户对一份“等待确认”的力量举计划的修改需求。先不要生成修改后的计划。
当前计划：${jsonEncode(plan.toJson())}
用户背景与计划配置：${jsonEncode(draft.toJson())}
用户修改要求：$request
已确认问答：
${session.promptTranscript.isEmpty ? '暂无' : session.promptTranscript}
用户对上一轮总结的修正：
${correction.isEmpty ? '无' : correction}

默认必须保留${plan.weeks}周、每周${plan.trainingDaysPerWeek}练、原开始日期和${plan.sessions.length}个训练日。
如果用户要求会改变日程、训练日数量或日期，必须明确提问并获得确认。
只能围绕用户明确提出的修改提问，不要擅自扩展。一次最多10个问题；信息足够时questions返回空数组。
问题类型只能是 yes_no、single、multiple、text。为选择题提供2-6个清晰选项。
返回JSON：
{"analysis":"简短分析","questions":[{"id":"q1","question":"问题","type":"yes_no|single|multiple|text","options":["选项"]}]}
不要输出修改后的训练计划，不要输出Markdown。
''';
    return _completeQuestions(
      messages: [
        {'role': 'system', 'content': '你是谨慎的力量举教练，只返回规定结构的JSON。'},
        {'role': 'user', 'content': prompt},
      ],
      maxTokens: AiTokenBudgets.clarification,
    );
  }

  Future<ClarificationSummary> summarizeTemplate({
    required String name,
    required String description,
    required String content,
    required List<String> imagePaths,
    required ClarificationSession session,
  }) async {
    final prompt =
        '''
请总结你对这份力量举模板的最终理解，供用户确认。不要生成训练计划。
模板名称：$name
模板描述：${description.isEmpty ? '无' : description}
内容：
${content.isEmpty ? '无' : content}
问答记录：
${session.promptTranscript}

请整理为结构化总结，内容必须包含模板结构、周期与强度安排、动作选择原则，以及尚未确认但将采用的合理假设。
返回JSON：
{"goal":"一句话概括模板","changes":["模板结构与周期安排"],"preserved":["保持不变或已经明确的内容"],"risks":["待确认假设或风险"]}
每个数组使用简短、可扫读的中文条目。不要输出Markdown。
''';
    final imageParts = await _encodedImageParts(imagePaths);
    return _completeSummary([
      {'role': 'system', 'content': '你是谨慎的力量举教练，只返回JSON。'},
      {
        'role': 'user',
        'content': <Map<String, dynamic>>[
          {'type': 'text', 'text': prompt},
          ...imageParts,
        ],
      },
    ], maxTokens: AiTokenBudgets.templateParsing);
  }

  Future<ClarificationSummary> summarizePlanRevision({
    required TrainingPlan plan,
    required String request,
    required ClarificationSession session,
  }) async {
    final prompt =
        '''
请总结你对用户计划修改需求的最终理解，供用户在真正修改前确认。
当前计划：${jsonEncode(plan.toJson())}
用户要求：$request
问答记录：
${session.promptTranscript}
请整理为结构化总结，明确列出将修改的训练日、动作、组数/重量/RPE、是否改变日程，以及不会改动的范围。
默认保持${plan.weeks}周、每周${plan.trainingDaysPerWeek}练、原开始日期和${plan.sessions.length}个训练日。
返回JSON：
{"goal":"一句话概括修改目标","changes":["将修改的训练日、动作和组数"],"preserved":["明确保持不变的日程和内容"],"risks":["潜在时长、恢复或动作冲突"]}
每个数组使用简短、可扫读的中文条目。不要生成或输出修改后的完整计划，不要输出Markdown。
''';
    return _completeSummary([
      {'role': 'system', 'content': '你是谨慎的力量举教练，只返回JSON。'},
      {'role': 'user', 'content': prompt},
    ], maxTokens: AiTokenBudgets.clarification);
  }

  Future<PlanRevisionResult> revisePlan({
    required TrainingPlan plan,
    required PlanDraft draft,
    required String request,
    required ClarificationSession session,
    required String confirmedSummary,
  }) async {
    final existingIds = plan.sessions.map((session) => session.id).toSet();
    final prompt =
        '''
根据已确认的需求生成“局部修改JSON”，不要重新输出完整计划。
当前计划：${jsonEncode(plan.toJson())}
背景：${jsonEncode(draft.toJson())}
用户要求：$request
已确认总结：$confirmedSummary
问答记录：
${session.promptTranscript}

必须保留${plan.weeks}周、每周${plan.trainingDaysPerWeek}练、原开始日期和${plan.sessions.length}个训练日。
只返回发生变化的训练日。sessionId必须来自当前计划；不要修改date、week或isDeload。
动作type只能是squat、bench、deadlift、accessory。每组必须包含合法weightKg、reps、rpe。
返回JSON：
{"summary":"修改摘要","cycleSummary":"可选的新周期说明","sessionUpdates":[{"sessionId":"原训练日id","phase":"阶段","exercises":[{"name":"动作","type":"accessory","notes":"说明","sets":[{"weightKg":20,"reps":12,"rpe":8}]}]}]}
不要输出Markdown。
''';
    Map<String, dynamic> decoded;
    try {
      decoded = await _completeJson(
        messages: [
          {'role': 'system', 'content': '你是专业力量举教练，只返回合法JSON。'},
          {'role': 'user', 'content': prompt},
        ],
        maxTokens: AiTokenBudgets.planGeneration,
      );
    } on Object catch (error) {
      throw AiRequestException('AI 修改计划失败：$error');
    }

    final updates = decoded['sessionUpdates'];
    if (updates is! List || updates.isEmpty) {
      throw const AiRequestException('AI 没有返回任何计划修改');
    }
    final sessions = [...plan.sessions];
    final changed = <String>{};
    for (final update in updates) {
      if (update is! Map) {
        throw const AiRequestException('AI 返回了无效的训练日修改');
      }
      final data = Map<String, dynamic>.from(update);
      final sessionId = data['sessionId'] as String?;
      final sessionIndex = sessions.indexWhere(
        (session) => session.id == sessionId,
      );
      if (sessionId == null ||
          !existingIds.contains(sessionId) ||
          sessionIndex < 0) {
        throw AiRequestException('AI 引用了不存在的训练日：$sessionId');
      }
      final exercises = _parsePatchExercises(data['exercises']);
      sessions[sessionIndex] = sessions[sessionIndex].copyWith(
        phase: data['phase'] as String? ?? sessions[sessionIndex].phase,
        exercises: exercises,
      );
      changed.add(sessionId);
    }
    final summary = decoded['summary'] as String? ?? confirmedSummary;
    final cycleSummary =
        decoded['cycleSummary'] as String? ?? plan.cycleSummary;
    return PlanRevisionResult(
      plan: plan.copyWith(
        sessions: sessions,
        cycleSummary: cycleSummary,
        updatedAt: DateTime.now().toUtc(),
      ),
      summary: summary,
      changedSessionIds: changed,
    );
  }

  Future<ClarificationRound> _completeQuestions({
    required List<Map<String, dynamic>> messages,
    required int maxTokens,
  }) async {
    try {
      final decoded = await _completeJson(
        messages: messages,
        maxTokens: maxTokens,
      );
      final rawQuestions = decoded['questions'];
      if (rawQuestions is! List) {
        throw const FormatException('缺少 questions');
      }
      final questions = rawQuestions
          .whereType<Map>()
          .map(
            (item) => ClarificationQuestion.fromAiJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .where((question) => question.prompt.isNotEmpty)
          .take(10)
          .toList(growable: false);
      return ClarificationRound(
        analysis: decoded['analysis'] as String? ?? '',
        questions: questions,
      );
    } on Object catch (error) {
      throw AiRequestException('AI 需求分析失败：$error');
    }
  }

  Future<ClarificationSummary> _completeSummary(
    List<Map<String, dynamic>> messages, {
    required int maxTokens,
  }) async {
    try {
      final decoded = await _completeJson(
        messages: messages,
        maxTokens: maxTokens,
      );
      final summary = ClarificationSummary.fromAiJson(decoded);
      if (summary.promptText.trim().isEmpty) {
        throw const FormatException('摘要为空');
      }
      return summary;
    } on Object catch (error) {
      throw AiRequestException('AI 总结生成失败：$error');
    }
  }

  Future<Map<String, dynamic>> _completeJson({
    required List<Map<String, dynamic>> messages,
    required int maxTokens,
  }) async {
    final configuration = await ref.read(aiConfigurationProvider.future);
    if (!configuration.isReady) {
      throw const AiRequestException('请先完成 AI 接入配置');
    }
    final apiKey = await ref
        .read(aiConfigurationProvider.notifier)
        .loadApiKey();
    if (apiKey == null || apiKey.isEmpty) {
      throw const AiRequestException('请先填写 API Key');
    }

    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final raw = await ref
            .read(aiGatewayProvider)
            .complete(
              settings: configuration.settings,
              apiKey: apiKey,
              messages: messages,
              maxTokens: maxTokens,
              requireJson: true,
            );
        final start = raw.indexOf('{');
        final end = raw.lastIndexOf('}');
        if (start < 0 || end <= start) {
          throw const FormatException('JSON not found');
        }
        final decoded = jsonDecode(raw.substring(start, end + 1));
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('JSON is not an object');
        }
        return decoded;
      } on AiRequestException catch (error) {
        lastError = error;
        final retryable =
            error.message.contains('JSON') ||
            error.message.contains('截断') ||
            error.message.contains('长度上限');
        if (!retryable) rethrow;
      } on FormatException catch (error) {
        lastError = error;
      }
    }
    throw AiRequestException('AI 未返回有效JSON：$lastError');
  }

  List<PlanExercise> _parsePatchExercises(Object? rawExercises) {
    if (rawExercises is! List || rawExercises.isEmpty) {
      throw const AiRequestException('AI 返回的训练日缺少动作');
    }
    return rawExercises
        .map((rawExercise) {
          if (rawExercise is! Map) {
            throw const AiRequestException('AI 返回了无效动作');
          }
          final data = Map<String, dynamic>.from(rawExercise);
          final rawSets = data['sets'];
          if (rawSets is! List || rawSets.isEmpty) {
            throw const AiRequestException('AI 返回的动作缺少组数据');
          }
          final sets = rawSets
              .map((rawSet) {
                if (rawSet is! Map) {
                  throw const AiRequestException('AI 返回了无效组数据');
                }
                final set = Map<String, dynamic>.from(rawSet);
                final weight = (set['weightKg'] as num?)?.toDouble();
                final reps = (set['reps'] as num?)?.toInt();
                final rpe = (set['rpe'] as num?)?.toDouble();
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
              })
              .toList(growable: false);
          return PlanExercise(
            id: const Uuid().v4(),
            name: data['name'] as String? ?? '未命名动作',
            type: LiftTypeJson.fromString(
              data['type'] as String? ?? 'accessory',
            ),
            notes: data['notes'] as String? ?? '',
            sets: sets,
          );
        })
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> _encodedImageParts(
    List<String> paths,
  ) async {
    final parts = <Map<String, dynamic>>[];
    for (final path in paths) {
      final file = File(path);
      if (!await file.exists()) {
        throw AiRequestException('找不到模板图片：${file.uri.pathSegments.last}');
      }
      final source = await file.readAsBytes();
      final decoded = img.decodeImage(source);
      if (decoded == null) {
        throw const AiRequestException('图片格式无法识别，请使用 JPEG、PNG、GIF 或 WebP');
      }
      final resized = _resizeImage(decoded);
      var upload = Uint8List.fromList(img.encodeJpg(resized, quality: 86));
      if (upload.length > 6 * 1024 * 1024) {
        upload = Uint8List.fromList(img.encodeJpg(resized, quality: 64));
      }
      if (upload.length > 6 * 1024 * 1024) {
        throw const AiRequestException('图片压缩后仍超过6MB，请裁剪后重试');
      }
      parts.add({
        'type': 'image_url',
        'image_url': {
          'url': 'data:image/jpeg;base64,${base64Encode(upload)}',
          'detail': 'low',
        },
      });
    }
    return parts;
  }

  img.Image _resizeImage(img.Image source) {
    const maxSide = 1800;
    if (source.width <= maxSide && source.height <= maxSide) {
      return source;
    }
    if (source.width >= source.height) {
      return img.copyResize(source, width: maxSide);
    }
    return img.copyResize(source, height: maxSide);
  }
}
