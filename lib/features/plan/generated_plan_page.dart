import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/design/load_system.dart';
import '../../core/theme/app_theme.dart';
import '../ai/ai_gateway.dart';
import '../ai/ai_task_activity.dart';
import '../ai/clarification_dialogs.dart';
import '../ai/clarification_models.dart';
import '../ai/clarification_repository.dart';
import '../ai/clarification_service.dart';
import '../ai/plan_revision_job.dart';
import '../backup/backup_service.dart';
import 'plan_day_editor_page.dart';
import 'plan_repository.dart';
import 'plan_switch_sheet.dart';
import 'training_plan.dart';

class GeneratedPlanPage extends ConsumerStatefulWidget {
  const GeneratedPlanPage({super.key});

  @override
  ConsumerState<GeneratedPlanPage> createState() => _GeneratedPlanPageState();
}

class _GeneratedPlanPageState extends ConsumerState<GeneratedPlanPage> {
  bool _busy = false;
  final Set<int> _expandedWeeks = {};
  ClarificationSession _revisionSession = const ClarificationSession();
  String _revisionRequest = '';
  ClarificationSummary? _revisionSummary;
  String? _revisionPlanId;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_restoreRevisionDraft);
  }

  @override
  Widget build(BuildContext context) {
    final candidate = ref.watch(candidatePlanProvider);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: '退出并保留草稿',
          onPressed: () => context.go('/plan'),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('确认训练计划'),
      ),
      body: candidate.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(child: Text('读取计划失败：$error')),
        data: (plan) => plan == null
            ? const Center(child: Text('没有待确认的计划'))
            : Stack(
                children: [
                  _PlanReview(
                    plan: plan,
                    onActivate: _activate,
                    onAiEdit: _aiEdit,
                    onManualEdit: _manualEdit,
                    aiEditLabel:
                        _revisionPlanId == plan.id &&
                            _revisionRequest.isNotEmpty
                        ? '继续 AI 修改'
                        : 'AI 修改',
                    revisionInProgress:
                        _revisionPlanId == plan.id &&
                        _revisionRequest.isNotEmpty,
                    expandedWeeks: _expandedWeeks,
                    onWeekExpansionChanged: (week, expanded) {
                      setState(() {
                        if (expanded) {
                          _expandedWeeks.add(week);
                        } else {
                          _expandedWeeks.remove(week);
                        }
                      });
                    },
                  ),
                  if (_busy)
                    const ColoredBox(
                      color: Color(0x66000000),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                ],
              ),
      ),
    );
  }

  Future<void> _activate(TrainingPlan plan) async {
    final selection = await showPlanSwitchSheet(context, plan: plan);
    if (selection == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(backupServiceProvider).createRecoveryPoint();
      await ref
          .read(planRepositoryProvider)
          .activatePlanAt(
            plan,
            startWeek: selection.startWeek,
            startDate: selection.startDate,
            consumeCandidate: true,
          );
      ref.read(planRepositoryProvider).deleteDraft();
      ref.invalidate(activePlanProvider);
      ref.invalidate(trainingPlansProvider);
      ref.invalidate(candidatePlanProvider);
      ref.invalidate(planDraftProvider);
      ref
          .read(clarificationRepositoryProvider)
          .clear(ClarificationRepository.planRevisionDraftId);
      if (mounted) context.go('/plan');
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('计划启用失败：$error')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _aiEdit(TrainingPlan plan) async {
    if (_revisionPlanId == plan.id && _revisionRequest.isNotEmpty) {
      await _continueRevision(plan);
      return;
    }
    final controller = TextEditingController();
    final request = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('让 AI 修改计划'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          autofocus: true,
          decoration: const InputDecoration(hintText: '例如：把第二周深蹲强度降低，增加卧推辅助量'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('提交修改'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (request == null || request.isEmpty || !mounted) return;

    setState(() {
      _revisionPlanId = plan.id;
      _revisionRequest = request;
      _revisionSession = const ClarificationSession();
      _revisionSummary = null;
    });
    _saveRevisionDraft();
    await _requestRevisionQuestions(plan);
  }

  Future<void> _manualEdit(TrainingPlan plan) async {
    final session = await showModalBottomSheet<PlanSession>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.82,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '选择要修改的训练日',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '共 ${plan.sessions.length} 次',
                      style: const TextStyle(color: AppColors.steel),
                    ),
                  ],
                ),
              ),
              const Divider(),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                  itemCount: plan.sessions.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final item = plan.sessions[index];
                    return ListTile(
                      title: Text(
                        '第${item.week}周 · ${DateFormat('M月d日').format(item.date)}',
                      ),
                      subtitle: Text(
                        item.exercises
                            .map((exercise) => exercise.name)
                            .join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: () => Navigator.pop(context, item),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (session == null || !mounted) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => PlanDayEditorPage(
          plan: plan,
          sessionId: session.id,
          candidate: true,
        ),
      ),
    );
    if (changed == true) {
      ref
          .read(clarificationRepositoryProvider)
          .clear(ClarificationRepository.planRevisionDraftId);
      if (mounted) {
        setState(() {
          _revisionPlanId = null;
          _revisionRequest = '';
          _revisionSession = const ClarificationSession();
          _revisionSummary = null;
        });
      }
      ref.invalidate(candidatePlanProvider);
    }
  }

  Future<void> _restoreRevisionDraft() async {
    final payload = ref
        .read(clarificationRepositoryProvider)
        .load(ClarificationRepository.planRevisionDraftId);
    if (payload == null || !mounted) return;
    setState(() {
      _revisionPlanId = payload['planId'] as String?;
      _revisionRequest = payload['request'] as String? ?? '';
      _revisionSession = ClarificationSession.fromJson(
        Map<String, dynamic>.from(payload['clarification'] as Map? ?? const {}),
      );
      _revisionSummary = _parseRevisionSummary(payload['summary']);
    });
  }

  void _saveRevisionDraft() {
    final planId = _revisionPlanId;
    if (planId == null || _revisionRequest.isEmpty) return;
    ref
        .read(clarificationRepositoryProvider)
        .save(
          id: ClarificationRepository.planRevisionDraftId,
          kind: ClarificationRepository.planRevisionDraftKind,
          payload: {
            'planId': planId,
            'request': _revisionRequest,
            'clarification': _revisionSession.toJson(),
            'summary': _revisionSummary?.toJson(),
          },
        );
  }

  Future<void> _continueRevision(TrainingPlan plan) async {
    if (_revisionSummary != null) {
      await _reviewRevisionSummary(plan, _revisionSummary!);
      return;
    }
    final position = _resumeRevisionPosition();
    if (position != null) {
      await _askRevisionQuestions(plan, position.$1, position.$2);
    } else if (_revisionSession.rounds.isNotEmpty) {
      await _summarizeRevision(plan);
    } else {
      await _requestRevisionQuestions(plan);
    }
  }

  Future<void> _requestRevisionQuestions(
    TrainingPlan plan, {
    String correction = '',
  }) async {
    setState(() => _busy = true);
    try {
      final draft = await ref.read(planDraftProvider.future);
      if (draft == null) throw const AiRequestException('计划配置草稿不存在');
      final round = await ref
          .read(aiClarificationServiceProvider)
          .askPlanRevisionQuestions(
            plan: plan,
            draft: draft,
            request: _revisionRequest,
            session: _revisionSession,
            correction: correction,
          );
      if (!mounted) return;
      if (round.questions.isEmpty) {
        await _summarizeRevision(plan);
        return;
      }
      final roundIndex = _revisionSession.rounds.length;
      setState(() {
        _revisionSession = _revisionSession.addRound(round);
        _revisionSummary = null;
      });
      _saveRevisionDraft();
      await _askRevisionQuestions(plan, roundIndex, 0);
    } on Object catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _askRevisionQuestions(
    TrainingPlan plan,
    int roundIndex,
    int questionIndex,
  ) async {
    await _showRevisionQuestions(
      plan,
      roundIndex,
      questionIndex,
      summarizeAfter: true,
    );
  }

  Future<bool> _showRevisionQuestions(
    TrainingPlan plan,
    int roundIndex,
    int questionIndex, {
    required bool summarizeAfter,
  }) async {
    final completed = await showClarificationQuestions(
      context: context,
      session: _revisionSession,
      startRoundIndex: roundIndex,
      startQuestionIndex: questionIndex,
      onChanged: (session) {
        setState(() => _revisionSession = session);
        _saveRevisionDraft();
      },
    );
    if (!mounted || !completed) return false;
    if (_revisionSession.rounds[roundIndex].questions.length >= 10) {
      final decision = await showClarificationLimitDialog(context);
      if (!mounted) return false;
      if (decision == ClarificationLimitDecision.supplement) {
        final text = await showClarificationCorrectionDialog(context);
        if (text != null && mounted) {
          setState(
            () => _revisionSession = _revisionSession.withSupplement(text),
          );
          _saveRevisionDraft();
        }
      }
      if (!mounted) return false;
    }
    if (summarizeAfter) await _summarizeRevision(plan);
    return completed;
  }

  Future<void> _summarizeRevision(TrainingPlan plan) async {
    setState(() => _busy = true);
    try {
      final summary = await ref
          .read(aiClarificationServiceProvider)
          .summarizePlanRevision(
            plan: plan,
            request: _revisionRequest,
            session: _revisionSession,
          );
      if (!mounted) return;
      setState(() {
        _revisionSummary = summary;
        _revisionSession = _revisionSession.withSummary(summary);
      });
      _saveRevisionDraft();
      await _reviewRevisionSummary(plan, summary);
    } on Object catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reviewRevisionSummary(
    TrainingPlan plan,
    ClarificationSummary summary,
  ) async {
    final decision = await showClarificationSummary(context, summary: summary);
    if (!mounted) return;
    switch (decision) {
      case ClarificationSummaryDecision.confirmed:
        await _generateRevision(plan, summary);
      case ClarificationSummaryDecision.editAnswers:
        final position = _firstRevisionQuestion();
        if (position == null) {
          await _requestRevisionQuestions(
            plan,
            correction: '用户认为上一轮理解不正确，请重新检查需求并继续提问。',
          );
          break;
        }
        final completed = await _showRevisionQuestions(
          plan,
          position.$1,
          position.$2,
          summarizeAfter: false,
        );
        if (completed && mounted) {
          await _requestRevisionQuestions(
            plan,
            correction: '用户认为上一轮理解不正确，并已返回修改答案。请重新检查需求。',
          );
        }
      case ClarificationSummaryDecision.incorrect:
        final correction = await showClarificationCorrectionDialog(context);
        if (correction != null && mounted) {
          setState(() => _revisionSummary = null);
          await _requestRevisionQuestions(plan, correction: correction);
        }
      case ClarificationSummaryDecision.cancelled:
        break;
    }
  }

  Future<void> _generateRevision(
    TrainingPlan plan,
    ClarificationSummary summary,
  ) async {
    setState(() => _busy = true);
    try {
      final draft = await ref.read(planDraftProvider.future);
      if (draft == null) throw const AiRequestException('计划配置草稿不存在');
      if (!mounted) return;
      final started = ref
          .read(planRevisionJobProvider.notifier)
          .start(
            plan: plan,
            draft: draft,
            request: _revisionRequest,
            session: _revisionSession,
            summary: summary,
          );
      if (!started) {
        showAiTaskBusyMessage(context);
        return;
      }
      setState(() {
        _revisionPlanId = null;
        _revisionRequest = '';
        _revisionSession = const ClarificationSession();
        _revisionSummary = null;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('计划已在后台生成，完成后会提示你')));
      context.go('/plan');
    } on Object catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  (int, int)? _firstRevisionQuestion() {
    for (
      var roundIndex = 0;
      roundIndex < _revisionSession.rounds.length;
      roundIndex++
    ) {
      if (_revisionSession.rounds[roundIndex].questions.isNotEmpty) {
        return (roundIndex, 0);
      }
    }
    return null;
  }

  (int, int)? _resumeRevisionPosition() {
    for (
      var roundIndex = 0;
      roundIndex < _revisionSession.rounds.length;
      roundIndex++
    ) {
      final questions = _revisionSession.rounds[roundIndex].questions;
      for (
        var questionIndex = 0;
        questionIndex < questions.length;
        questionIndex++
      ) {
        if (!questions[questionIndex].isAnswered) {
          return (roundIndex, questionIndex);
        }
      }
    }
    return null;
  }

  void _showError(Object error) {
    if (!mounted) return;
    final message = error is AiRequestException ? error.message : '$error';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('修改失败：$message')));
  }

  ClarificationSummary? _parseRevisionSummary(Object? value) {
    if (value is Map) {
      return ClarificationSummary.fromJson(Map<String, dynamic>.from(value));
    }
    if (value is String && value.isNotEmpty) {
      return ClarificationSummary.fromLegacy(value);
    }
    return null;
  }
}

class _PlanReview extends StatelessWidget {
  const _PlanReview({
    required this.plan,
    required this.onActivate,
    required this.onAiEdit,
    required this.onManualEdit,
    required this.aiEditLabel,
    required this.revisionInProgress,
    required this.expandedWeeks,
    required this.onWeekExpansionChanged,
  });

  final TrainingPlan plan;
  final ValueChanged<TrainingPlan> onActivate;
  final ValueChanged<TrainingPlan> onAiEdit;
  final ValueChanged<TrainingPlan> onManualEdit;
  final String aiEditLabel;
  final bool revisionInProgress;
  final Set<int> expandedWeeks;
  final void Function(int week, bool expanded) onWeekExpansionChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: appPagePadding(context, top: 16),
      children: [
        SleeveSurface(
          color: AppColors.carbon,
          accent: AppColors.loadingYellow,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  PlateDot(color: AppColors.loadingYellow),
                  SizedBox(width: 8),
                  Text(
                    '等待确认',
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                plan.name,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${plan.weeks}周 · 每周${plan.trainingDaysPerWeek}练 · ${plan.sessions.length}次训练',
                style: AppType.data.copyWith(color: Colors.white70),
              ),
              if (plan.cycleSummary.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  plan.cycleSummary,
                  style: const TextStyle(color: Colors.white70, height: 1.5),
                ),
              ],
            ],
          ),
        ),
        if (revisionInProgress) ...[
          const SizedBox(height: 14),
          SleeveSurface(
            accent: AppColors.loadingYellow,
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const Icon(
                  Icons.question_answer_outlined,
                  color: AppColors.plateBlue,
                ),
                const SizedBox(width: 10),
                const Expanded(child: Text('有一轮 AI 修改问答尚未完成，点击“继续 AI 修改”继续。')),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        for (final week in plan.sessions.map((item) => item.week).toSet())
          _WeekPlan(
            key: ValueKey('generated-plan-week-$week'),
            week: week,
            sessions: plan.sessions
                .where((session) => session.week == week)
                .toList(),
            expanded: expandedWeeks.contains(week),
            onExpansionChanged: (expanded) {
              onWeekExpansionChanged(week, expanded);
            },
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => onActivate(plan),
          child: const Text('确认使用此计划'),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => onManualEdit(plan),
                child: const Text('手动修改'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                onPressed: () => onAiEdit(plan),
                child: Text(aiEditLabel),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _WeekPlan extends StatelessWidget {
  const _WeekPlan({
    super.key,
    required this.week,
    required this.sessions,
    required this.expanded,
    required this.onExpansionChanged,
  });

  final int week;
  final List<PlanSession> sessions;
  final bool expanded;
  final ValueChanged<bool> onExpansionChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        initiallyExpanded: expanded,
        maintainState: true,
        onExpansionChanged: onExpansionChanged,
        title: Text(
          '第$week周${sessions.first.isDeload ? ' · 减载' : ''}',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text('${sessions.length}次训练'),
        children: [
          for (final session in sessions)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        DateFormat('M月d日 EEEE').format(session.date),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      if (session.phase.isNotEmpty)
                        Text(
                          session.phase,
                          style: const TextStyle(color: AppColors.steel),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columnSpacing: 22,
                      columns: const [
                        DataColumn(label: Text('动作')),
                        DataColumn(label: Text('组')),
                        DataColumn(label: Text('kg')),
                        DataColumn(label: Text('次数')),
                        DataColumn(label: Text('RPE')),
                      ],
                      rows: [
                        for (final exercise in session.exercises)
                          for (
                            var index = 0;
                            index < exercise.sets.length;
                            index++
                          )
                            DataRow(
                              cells: [
                                DataCell(
                                  Text(
                                    index == 0 ? exercise.name : '',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                DataCell(Text('${index + 1}')),
                                DataCell(
                                  Text(_format(exercise.sets[index].weightKg)),
                                ),
                                DataCell(Text('${exercise.sets[index].reps}')),
                                DataCell(
                                  Text(_format(exercise.sets[index].rpe)),
                                ),
                              ],
                            ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _format(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';
}
