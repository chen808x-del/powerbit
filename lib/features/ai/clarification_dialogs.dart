import 'package:flutter/material.dart';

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
  required String summary,
}) async {
  return await showDialog<ClarificationSummaryDecision>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('确认 AI 的理解'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: SingleChildScrollView(child: SelectableText(summary)),
          ),
          actionsAlignment: MainAxisAlignment.end,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                ClarificationSummaryDecision.cancelled,
              ),
              child: const Text('稍后继续'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                ClarificationSummaryDecision.editAnswers,
              ),
              child: const Text('返回修改答案'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(
                context,
                ClarificationSummaryDecision.incorrect,
              ),
              child: const Text('不正确'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                ClarificationSummaryDecision.confirmed,
              ),
              child: const Text('确认理解'),
            ),
          ],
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
  required String summary,
  required Set<String> changedSessionIds,
}) async {
  final beforeById = {
    for (final session in before.sessions) session.id: session,
  };
  final afterById = {for (final session in after.sessions) session.id: session};
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('确认计划修改'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680, maxHeight: 620),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(summary),
                  const SizedBox(height: 16),
                  for (final sessionId in changedSessionIds)
                    _SessionDiff(
                      before: beforeById[sessionId],
                      after: afterById[sessionId],
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消，保留原计划'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('应用修改'),
            ),
          ],
        ),
      ) ??
      false;
}

class _SessionDiff extends StatelessWidget {
  const _SessionDiff({required this.before, required this.after});

  final PlanSession? before;
  final PlanSession? after;

  @override
  Widget build(BuildContext context) {
    final target = after ?? before;
    if (target == null) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        initiallyExpanded: true,
        title: Text(
          '第${target.week}周 · ${target.date.month}月${target.date.day}日',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '修改前',
              style: AppType.dataSmall.copyWith(
                color: AppColors.steel,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              _sessionText(before),
              style: const TextStyle(color: AppColors.steel),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '修改后',
              style: AppType.dataSmall.copyWith(
                color: AppColors.plateBlue,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              _sessionText(after),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  String _sessionText(PlanSession? session) {
    if (session == null) return '无';
    return session.exercises
        .map(
          (exercise) =>
              '${exercise.name}：${exercise.sets.map((set) => '${_number(set.weightKg)}kg×${set.reps}@${_number(set.rpe)}').join(' / ')}',
        )
        .join('\n');
  }

  String _number(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';
}
