import 'package:flutter/material.dart';

import '../../core/design/load_system.dart';
import '../../core/theme/app_theme.dart';
import 'clarification_models.dart';
import '../plan/training_plan.dart';

enum ClarificationSummaryDecision {
  confirmed,
  incorrect,
  editAnswers,
  cancelled,
}

enum ClarificationLimitDecision { continueNow, supplement }

class _QuestionRef {
  const _QuestionRef({
    required this.roundIndex,
    required this.questionIndex,
    required this.question,
    required this.roundAnalysis,
  });

  final int roundIndex;
  final int questionIndex;
  final ClarificationQuestion question;
  final String roundAnalysis;
}

Future<bool> showClarificationQuestions({
  required BuildContext context,
  required ClarificationSession session,
  required int startRoundIndex,
  required int startQuestionIndex,
  required ValueChanged<ClarificationSession> onChanged,
}) async {
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => ClarificationQuestionsDialog(
          initialSession: session,
          startRoundIndex: startRoundIndex,
          startQuestionIndex: startQuestionIndex,
          onChanged: onChanged,
        ),
      ) ??
      false;
}

class ClarificationQuestionsDialog extends StatefulWidget {
  const ClarificationQuestionsDialog({
    super.key,
    required this.initialSession,
    required this.startRoundIndex,
    required this.startQuestionIndex,
    required this.onChanged,
  });

  final ClarificationSession initialSession;
  final int startRoundIndex;
  final int startQuestionIndex;
  final ValueChanged<ClarificationSession> onChanged;

  @override
  State<ClarificationQuestionsDialog> createState() =>
      _ClarificationQuestionsDialogState();
}

class _ClarificationQuestionsDialogState
    extends State<ClarificationQuestionsDialog> {
  late ClarificationSession _session = widget.initialSession;
  late final List<_QuestionRef> _questions = [
    for (var roundIndex = 0; roundIndex < _session.rounds.length; roundIndex++)
      for (
        var questionIndex = 0;
        questionIndex < _session.rounds[roundIndex].questions.length;
        questionIndex++
      )
        _QuestionRef(
          roundIndex: roundIndex,
          questionIndex: questionIndex,
          question: _session.rounds[roundIndex].questions[questionIndex],
          roundAnalysis: _session.rounds[roundIndex].analysis,
        ),
  ];
  late int _current = _initialIndex();
  String? _error;

  int _initialIndex() {
    for (var index = 0; index < _questions.length; index++) {
      final item = _questions[index];
      if (item.roundIndex == widget.startRoundIndex &&
          item.questionIndex == widget.startQuestionIndex) {
        return index;
      }
    }
    return _questions.isEmpty ? 0 : _questions.length - 1;
  }

  @override
  Widget build(BuildContext context) {
    if (_questions.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context, true);
      });
      return const SizedBox.shrink();
    }
    final item = _questions[_current];
    final round = _session.rounds[item.roundIndex];
    final question = round.questions[item.questionIndex];
    final isLast = _current == _questions.length - 1;
    final total = round.questions.length;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 760),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '确认训练需求',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: '保存并退出',
                    onPressed: () => Navigator.pop(context, false),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '第 ${item.questionIndex + 1}/$total 问',
                style: AppType.data.copyWith(
                  color: AppColors.plateBlue,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                item.roundAnalysis,
                style: const TextStyle(color: AppColors.steel),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: _QuestionEditor(
                    key: ValueKey(question.id),
                    question: question,
                    onChanged: (value) {
                      final updated = _session.replaceQuestion(
                        item.roundIndex,
                        item.questionIndex,
                        value,
                      );
                      setState(() {
                        _session = updated;
                        _error = null;
                      });
                      widget.onChanged(updated);
                    },
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.collarRed),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  if (_current > 0)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() {
                          _current--;
                          _error = null;
                        }),
                        child: const Text('上一条'),
                      ),
                    ),
                  if (_current > 0) const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: () => _advance(question, isLast: isLast),
                      child: Text(isLast ? '完成本轮问答' : '下一条'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _advance(ClarificationQuestion question, {required bool isLast}) {
    if (!question.isAnswered) {
      setState(() => _error = '请完成本题后再继续');
      return;
    }
    if (isLast) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _current++;
      _error = null;
    });
  }
}

class _QuestionEditor extends StatefulWidget {
  const _QuestionEditor({
    super.key,
    required this.question,
    required this.onChanged,
  });

  final ClarificationQuestion question;
  final ValueChanged<ClarificationQuestion> onChanged;

  @override
  State<_QuestionEditor> createState() => _QuestionEditorState();
}

class _QuestionEditorState extends State<_QuestionEditor> {
  late final TextEditingController _custom = TextEditingController(
    text: widget.question.customText,
  );

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final question = widget.question;
    final options =
        question.type == ClarificationQuestionType.yesNo &&
            question.options.isEmpty
        ? const ['是', '否']
        : question.options;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          question.prompt,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            height: 1.4,
          ),
        ),
        if (options.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in options) _optionChip(option, question),
            ],
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _custom,
          minLines: question.type == ClarificationQuestionType.text ? 4 : 2,
          maxLines: 6,
          decoration: InputDecoration(
            labelText: question.type == ClarificationQuestionType.text
                ? '填写回答'
                : '补充说明（可选）',
          ),
          onChanged: (value) {
            widget.onChanged(question.copyWithAnswer(customText: value));
          },
        ),
      ],
    );
  }

  Widget _optionChip(String option, ClarificationQuestion question) {
    final selected = question.selectedOptions.contains(option);
    if (question.type == ClarificationQuestionType.multipleChoice) {
      return FilterChip(
        label: Text(option),
        selected: selected,
        onSelected: (value) {
          final values = [...question.selectedOptions];
          value ? values.add(option) : values.remove(option);
          widget.onChanged(question.copyWithAnswer(selectedOptions: values));
        },
      );
    }
    return ChoiceChip(
      label: Text(option),
      selected: selected,
      onSelected: (_) {
        widget.onChanged(question.copyWithAnswer(selectedOptions: [option]));
      },
    );
  }
}

Future<ClarificationSummaryDecision> showClarificationSummary(
  BuildContext context, {
  required ClarificationSummary summary,
}) async {
  return await Navigator.of(context).push<ClarificationSummaryDecision>(
        MaterialPageRoute(
          builder: (context) => _ClarificationSummaryPage(summary: summary),
        ),
      ) ??
      ClarificationSummaryDecision.cancelled;
}

Future<String?> showClarificationCorrectionDialog(BuildContext context) async {
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('哪里理解不正确？'),
      content: TextField(
        controller: controller,
        autofocus: true,
        minLines: 3,
        maxLines: 8,
        decoration: const InputDecoration(hintText: '说明需要修正或补充的内容'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: const Text('重新分析'),
        ),
      ],
    ),
  );
  controller.dispose();
  return result == null || result.isEmpty ? null : result;
}

Future<ClarificationLimitDecision> showClarificationLimitDialog(
  BuildContext context,
) async {
  return await showDialog<ClarificationLimitDecision>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('本轮已达到10个问题'),
          content: const Text('按当前理解继续，或再补充一次信息后再生成总结。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                ClarificationLimitDecision.continueNow,
              ),
              child: const Text('按当前理解继续'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, ClarificationLimitDecision.supplement),
              child: const Text('补充信息'),
            ),
          ],
        ),
      ) ??
      ClarificationLimitDecision.continueNow;
}

Future<bool> showPlanRevisionDiffDialog(
  BuildContext context, {
  required TrainingPlan before,
  required TrainingPlan after,
  required ClarificationSummary summary,
}) async {
  final beforeById = {
    for (final session in before.sessions) session.id: session,
  };
  final afterById = {for (final session in after.sessions) session.id: session};
  final sessionIds = {...beforeById.keys, ...afterById.keys};
  return await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (context) => _PlanRevisionDiffPage(
            summary: summary,
            sessionPairs: [
              for (final sessionId in sessionIds)
                (beforeById[sessionId], afterById[sessionId]),
            ],
          ),
        ),
      ) ??
      false;
}

class _ClarificationSummaryPage extends StatelessWidget {
  const _ClarificationSummaryPage({required this.summary});

  final ClarificationSummary summary;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: '稍后继续',
          onPressed: () =>
              Navigator.pop(context, ClarificationSummaryDecision.cancelled),
          icon: const Icon(Icons.close),
        ),
        title: const Text('确认 AI 的理解'),
      ),
      body: ListView(
        padding: appPagePadding(context, top: 14, bottom: 140),
        children: [
          SleeveSurface(
            color: AppColors.carbon,
            accent: AppColors.loadingYellow,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const LoadPill(
                  label: '确认后才会生成',
                  color: AppColors.loadingYellow,
                ),
                const SizedBox(height: 14),
                Text(
                  summary.goal.isEmpty ? '请确认本次需求理解' : summary.goal,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (summary.changes.isNotEmpty)
            _SummarySection(
              title: '将修改',
              accent: AppColors.plateBlue,
              items: summary.changes,
            ),
          if (summary.preserved.isNotEmpty) ...[
            const SizedBox(height: 12),
            _SummarySection(
              title: '保持不变',
              accent: AppColors.plateGreen,
              items: summary.preserved,
            ),
          ],
          if (summary.risks.isNotEmpty) ...[
            const SizedBox(height: 12),
            _SummarySection(
              title: '需要注意',
              accent: AppColors.loadingYellow,
              items: summary.risks,
            ),
          ],
          if (summary.changes.isEmpty &&
              summary.preserved.isEmpty &&
              summary.risks.isEmpty &&
              summary.raw.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(summary.raw),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(
                      context,
                      ClarificationSummaryDecision.cancelled,
                    ),
                    child: const Text('稍后继续'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(
                      context,
                      ClarificationSummaryDecision.editAnswers,
                    ),
                    child: const Text('返回修改答案'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  ClarificationSummaryDecision.confirmed,
                ),
                child: const Text('确认理解'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummarySection extends StatelessWidget {
  const _SummarySection({
    required this.title,
    required this.accent,
    required this.items,
  });

  final String title;
  final Color accent;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return SleeveSurface(
      accent: accent,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          for (var index = 0; index < items.length; index++) ...[
            if (index > 0) const SizedBox(height: 7),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: PlateDot(color: accent, size: 8),
                ),
                const SizedBox(width: 9),
                Expanded(child: Text(items[index])),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PlanRevisionDiffPage extends StatefulWidget {
  const _PlanRevisionDiffPage({
    required this.summary,
    required this.sessionPairs,
  });

  final ClarificationSummary summary;
  final List<(PlanSession?, PlanSession?)> sessionPairs;

  @override
  State<_PlanRevisionDiffPage> createState() => _PlanRevisionDiffPageState();
}

class _PlanRevisionDiffPageState extends State<_PlanRevisionDiffPage> {
  final Set<int> _expandedWeeks = {};

  @override
  Widget build(BuildContext context) {
    final changedSessions = widget.sessionPairs
        .where((pair) => _sessionHasChanges(pair.$1, pair.$2))
        .toList();
    final changedExerciseCount = changedSessions.fold<int>(
      0,
      (total, pair) => total + _changedExercises(pair.$1, pair.$2).length,
    );
    final weeks = <int, List<(PlanSession?, PlanSession?)>>{};
    for (final pair in widget.sessionPairs) {
      final week = (pair.$2 ?? pair.$1)?.week ?? 0;
      weeks.putIfAbsent(week, () => []).add(pair);
    }
    final sortedWeeks = weeks.keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: '保留原计划',
          onPressed: () => Navigator.pop(context, false),
          icon: const Icon(Icons.close),
        ),
        title: const Text('查看计划修改'),
      ),
      body: ListView(
        padding: appPagePadding(context, top: 14, bottom: 140),
        children: [
          SleeveSurface(
            color: AppColors.carbon,
            accent: AppColors.plateBlue,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const LoadPill(label: '日程保持不变', color: AppColors.plateGreen),
                const SizedBox(height: 14),
                Text(
                  widget.summary.goal.isEmpty ? '计划修改摘要' : widget.summary.goal,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _Metric(value: '${changedSessions.length}', label: '训练日'),
                    const SizedBox(width: 28),
                    _Metric(value: '$changedExerciseCount', label: '动作'),
                  ],
                ),
              ],
            ),
          ),
          if (widget.summary.changes.isNotEmpty) ...[
            const SizedBox(height: 14),
            _SummarySection(
              title: '修改内容',
              accent: AppColors.plateBlue,
              items: widget.summary.changes,
            ),
          ],
          if (widget.summary.risks.isNotEmpty) ...[
            const SizedBox(height: 12),
            _SummarySection(
              title: '影响与注意',
              accent: AppColors.loadingYellow,
              items: widget.summary.risks,
            ),
          ],
          const SizedBox(height: 18),
          Text('前后对比', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          for (var index = 0; index < sortedWeeks.length; index++)
            _WeekDiffCard(
              week: sortedWeeks[index],
              pairs: weeks[sortedWeeks[index]]!,
              expanded: _expandedWeeks.contains(sortedWeeks[index]),
              onExpansionChanged: (expanded) {
                setState(() {
                  if (expanded) {
                    _expandedWeeks.add(sortedWeeks[index]);
                  } else {
                    _expandedWeeks.remove(sortedWeeks[index]);
                  }
                });
              },
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('保留原计划'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('应用修改'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekDiffCard extends StatelessWidget {
  const _WeekDiffCard({
    required this.week,
    required this.pairs,
    required this.expanded,
    required this.onExpansionChanged,
  });

  final int week;
  final List<(PlanSession?, PlanSession?)> pairs;
  final bool expanded;
  final ValueChanged<bool> onExpansionChanged;

  @override
  Widget build(BuildContext context) {
    final changedPairs = pairs
        .where((pair) => _sessionHasChanges(pair.$1, pair.$2))
        .toList();
    final actionCount = changedPairs.fold<int>(
      0,
      (total, pair) => total + _changedExercises(pair.$1, pair.$2).length,
    );
    return Card(
      key: ValueKey('plan-diff-week-$week'),
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        initiallyExpanded: expanded,
        maintainState: true,
        onExpansionChanged: onExpansionChanged,
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: Text(
          '第$week周',
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
        ),
        subtitle: Text(
          changedPairs.isEmpty
              ? '无计划变化'
              : '${changedPairs.length} 个训练日 · $actionCount 个动作变化',
        ),
        children: changedPairs.isEmpty
            ? const [
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('本周计划无改变'),
                  ),
                ),
              ]
            : [
                for (var index = 0; index < changedPairs.length; index++) ...[
                  if (index > 0) const Divider(height: 24),
                  _SessionDiff(
                    before: changedPairs[index].$1,
                    after: changedPairs[index].$2,
                  ),
                ],
              ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          value,
          style: AppType.dataLarge.copyWith(color: Colors.white, fontSize: 28),
        ),
        const SizedBox(width: 5),
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Text(label, style: const TextStyle(color: Colors.white54)),
        ),
      ],
    );
  }
}

class _SessionDiff extends StatelessWidget {
  const _SessionDiff({required this.before, required this.after});

  final PlanSession? before;
  final PlanSession? after;

  @override
  Widget build(BuildContext context) {
    final target = after ?? before;
    if (target == null) return const SizedBox.shrink();
    final changes = _changedExercises(before, after);
    final beforePhase = before?.phase ?? '';
    final afterPhase = after?.phase ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${target.date.month}月${target.date.day}日',
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
        ),
        if (beforePhase != afterPhase) ...[
          const SizedBox(height: 7),
          Text(
            '阶段：${beforePhase.isEmpty ? '无' : beforePhase}'
            ' → ${afterPhase.isEmpty ? '无' : afterPhase}',
            style: const TextStyle(
              color: AppColors.plateBlue,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 10),
        for (var index = 0; index < changes.length; index++) ...[
          if (index > 0) const Divider(height: 24),
          _ExerciseComparison(change: changes[index]),
        ],
      ],
    );
  }
}

class _ExerciseComparison extends StatelessWidget {
  const _ExerciseComparison({required this.change});

  final _ExerciseChange change;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          change.after?.name ?? change.before?.name ?? '动作',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _ComparisonColumn(
                title: '修改前',
                color: AppColors.steel,
                exercise: change.before,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 7, vertical: 24),
              child: Icon(Icons.arrow_forward, size: 18),
            ),
            Expanded(
              child: _ComparisonColumn(
                title: '修改后',
                color: AppColors.plateGreen,
                exercise: change.after,
                emphasized: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ComparisonColumn extends StatelessWidget {
  const _ComparisonColumn({
    required this.title,
    required this.color,
    required this.exercise,
    this.emphasized = false,
  });

  final String title;
  final Color color;
  final PlanExercise? exercise;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final sets = exercise?.sets ?? const <PlannedSet>[];
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: emphasized ? 0.11 : 0.055),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppType.dataSmall.copyWith(color: color, fontSize: 13),
          ),
          const SizedBox(height: 7),
          if (sets.isEmpty)
            Text(
              emphasized ? '已移除' : '无',
              style: const TextStyle(color: AppColors.steel),
            )
          else
            for (var index = 0; index < sets.length; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '${index + 1}. ${_number(sets[index].weightKg)}kg × '
                  '${sets[index].reps} · RPE ${_number(sets[index].rpe)}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
        ],
      ),
    );
  }

  String _number(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';
}

class _ExerciseChange {
  const _ExerciseChange({this.before, this.after});

  final PlanExercise? before;
  final PlanExercise? after;
}

List<_ExerciseChange> _changedExercises(
  PlanSession? before,
  PlanSession? after,
) {
  final beforeMap = {
    for (final exercise in before?.exercises ?? const <PlanExercise>[])
      exercise.name: exercise,
  };
  final afterMap = {
    for (final exercise in after?.exercises ?? const <PlanExercise>[])
      exercise.name: exercise,
  };
  final names = {...beforeMap.keys, ...afterMap.keys};
  return [
    for (final name in names)
      if (!_sameExerciseSets(beforeMap[name], afterMap[name]))
        _ExerciseChange(before: beforeMap[name], after: afterMap[name]),
  ];
}

bool _sameExerciseSets(PlanExercise? before, PlanExercise? after) {
  if (before == null || after == null) return false;
  if (before.sets.length != after.sets.length) return false;
  for (var index = 0; index < before.sets.length; index++) {
    final left = before.sets[index];
    final right = after.sets[index];
    if (left.weightKg != right.weightKg ||
        left.reps != right.reps ||
        left.rpe != right.rpe) {
      return false;
    }
  }
  return true;
}

bool _sessionHasChanges(PlanSession? before, PlanSession? after) {
  if (before == null || after == null) return true;
  if (before.week != after.week ||
      before.date.year != after.date.year ||
      before.date.month != after.date.month ||
      before.date.day != after.date.day ||
      before.phase != after.phase ||
      before.isDeload != after.isDeload ||
      before.isLocked != after.isLocked ||
      before.isSkipped != after.isSkipped ||
      before.isMakeupPending != after.isMakeupPending) {
    return true;
  }
  return _changedExercises(before, after).isNotEmpty;
}
