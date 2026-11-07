import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../ai/plan_generation_service.dart';
import '../plan/plan_repository.dart';
import '../plan/training_plan.dart';
import 'workout_log.dart';
import 'workout_repository.dart';

class WorkoutPage extends ConsumerStatefulWidget {
  const WorkoutPage({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends ConsumerState<WorkoutPage> {
  WorkoutLog? _workout;
  TrainingPlan? _plan;
  PlanSession? _session;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final plan = await ref.read(activePlanProvider.future);
      if (plan == null) throw StateError('没有当前训练计划');
      PlanSession? session;
      for (final item in plan.sessions) {
        if (item.id == widget.sessionId) {
          session = item;
          break;
        }
      }
      if (session == null) throw StateError('找不到今天对应的训练');
      final workout = ref
          .read(workoutRepositoryProvider)
          .startOrResume(plan: plan, session: session);
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _session = session;
        _workout = workout;
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('训练')),
        body: Center(child: Text(_error!)),
      );
    }
    if (_workout == null || _plan == null || _session == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final completed = _workout!.exercises
        .expand((exercise) => exercise.sets)
        .where((set) => set.status != SetStatus.pending)
        .length;
    final total = _workout!.exercises
        .expand((exercise) => exercise.sets)
        .length;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text('第${_session!.week}周训练'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _requestEnd,
            child: const Text('结束训练'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
            child: Column(
              children: [
                Row(
                  children: [
                    Text('已完成 $completed / $total 组'),
                    const Spacer(),
                    if (_session!.isDeload)
                      const Text(
                        '减载周',
                        style: TextStyle(color: AppColors.ember),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: total == 0 ? 0 : completed / total,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(99),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              itemCount: _workout!.exercises.length,
              itemBuilder: (context, exerciseIndex) {
                return _ExerciseCard(
                  exercise: _workout!.exercises[exerciseIndex],
                  onSetChanged: (setIndex, value) =>
                      _updateSet(exerciseIndex, setIndex, value),
                  onComplete: (setIndex) =>
                      _completeSet(exerciseIndex, setIndex),
                  onSkip: (setIndex) => _skipSet(exerciseIndex, setIndex),
                  onReset: (setIndex) => _resetSet(exerciseIndex, setIndex),
                  onSkipExercise: () => _skipExercise(exerciseIndex),
                  onAddSet: () => _addSet(exerciseIndex),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _addExercise,
                    icon: const Icon(Icons.add),
                    label: const Text('添加动作'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : _requestEnd,
                    child: const Text('完成训练'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _updateSet(int exerciseIndex, int setIndex, PerformedSet value) {
    final exercises = [..._workout!.exercises];
    final sets = [...exercises[exerciseIndex].sets];
    sets[setIndex] = value;
    exercises[exerciseIndex] = exercises[exerciseIndex].copyWith(sets: sets);
    _save(_workout!.copyWith(exercises: exercises));
  }

  Future<void> _completeSet(int exerciseIndex, int setIndex) async {
    final exercise = _workout!.exercises[exerciseIndex];
    final set = exercise.sets[setIndex];
    final updated = set.copyWith(
      actualWeightKg: set.actualWeightKg ?? set.planned.weightKg,
      actualReps: set.actualReps ?? set.planned.reps,
      actualRpe: set.actualRpe ?? set.planned.rpe,
      status: SetStatus.completed,
    );
    _updateSet(exerciseIndex, setIndex, updated);

    final actualRpe = updated.actualRpe!;
    if ((actualRpe - set.planned.rpe).abs() >= 1.5) {
      await _requestRpeAdjustment(
        exerciseIndex: exerciseIndex,
        exerciseName: exercise.name,
        set: updated,
      );
    }
  }

  void _skipSet(int exerciseIndex, int setIndex) {
    final exercise = _workout!.exercises[exerciseIndex];
    _updateSet(
      exerciseIndex,
      setIndex,
      exercise.sets[setIndex].copyWith(status: SetStatus.skipped),
    );
  }

  void _skipExercise(int exerciseIndex) {
    final exercises = [..._workout!.exercises];
    final exercise = exercises[exerciseIndex];
    exercises[exerciseIndex] = exercise.copyWith(
      sets: [
        for (final set in exercise.sets)
          set.status == SetStatus.completed
              ? set
              : set.copyWith(status: SetStatus.skipped),
      ],
    );
    _save(_workout!.copyWith(exercises: exercises));
  }

  void _resetSet(int exerciseIndex, int setIndex) {
    final exercise = _workout!.exercises[exerciseIndex];
    _updateSet(
      exerciseIndex,
      setIndex,
      exercise.sets[setIndex].copyWith(status: SetStatus.pending),
    );
  }

  void _addSet(int exerciseIndex) {
    final exercises = [..._workout!.exercises];
    final exercise = exercises[exerciseIndex];
    final last = exercise.sets.isEmpty
        ? const PlannedSet(weightKg: 20, reps: 8, rpe: 7)
        : exercise.sets.last.planned;
    exercises[exerciseIndex] = exercise.copyWith(
      sets: [
        ...exercise.sets,
        PerformedSet(planned: last, wasAdded: true),
      ],
    );
    _save(_workout!.copyWith(exercises: exercises));
  }

  Future<void> _addExercise() async {
    final name = TextEditingController();
    var type = LiftType.accessory;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('添加计划外动作'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(labelText: '动作名称'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<LiftType>(
                initialValue: type,
                decoration: const InputDecoration(labelText: '类型'),
                items: LiftType.values
                    .map(
                      (item) => DropdownMenuItem(
                        value: item,
                        child: Text(item.label),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setDialogState(() => type = value);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('添加'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && name.text.trim().isNotEmpty) {
      final exercises = [
        ..._workout!.exercises,
        PerformedExercise(
          id: const Uuid().v4(),
          name: name.text.trim(),
          type: type,
          planned: false,
          sets: const [
            PerformedSet(
              planned: PlannedSet(weightKg: 20, reps: 8, rpe: 7),
              wasAdded: true,
            ),
          ],
        ),
      ];
      _save(_workout!.copyWith(exercises: exercises));
    }
    name.dispose();
  }

  void _save(WorkoutLog workout) {
    setState(() => _workout = workout);
    ref.read(workoutRepositoryProvider).save(workout);
    ref.invalidate(workoutBySessionProvider(widget.sessionId));
    ref.invalidate(workoutLogsProvider);
    ref.invalidate(workoutByIdProvider(workout.id));
  }

  Future<void> _requestRpeAdjustment({
    required int exerciseIndex,
    required String exerciseName,
    required PerformedSet set,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final suggestion = await ref
          .read(planGenerationServiceProvider)
          .suggestLoadAdjustment(
            exerciseName: exerciseName,
            planned: set.planned,
            actualRpe: set.actualRpe!,
          );
      if (!mounted) return;
      final action = await showModalBottomSheet<String>(
        context: context,
        builder: (context) => Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                suggestion.direction == 'increase' ? '该组可能太轻松' : '该组可能太困难',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(suggestion.message),
              const SizedBox(height: 12),
              Text(
                '建议后续组使用 ${_format(suggestion.suggestedWeightKg)} kg',
                style: const TextStyle(
                  color: AppColors.ember,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => Navigator.pop(context, 'accept'),
                child: const Text('采用建议'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, 'manual'),
                child: const Text('手动修改'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, 'ignore'),
                child: const Text('不调整'),
              ),
            ],
          ),
        ),
      );
      if (action == 'accept') {
        _applySuggestedWeight(exerciseIndex, suggestion.suggestedWeightKg);
      } else if (action == 'manual') {
        if (!mounted) return;
        await _manualWeight(exerciseIndex);
      }
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('AI 调整不可用，已保持原计划')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _manualWeight(int exerciseIndex) async {
    final controller = TextEditingController();
    final value = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('后续组重量'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: '重量', suffixText: 'kg'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, double.tryParse(controller.text)),
            child: const Text('应用'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null && value >= 0) {
      _applySuggestedWeight(exerciseIndex, value);
    }
  }

  void _applySuggestedWeight(int exerciseIndex, double weight) {
    final exercises = [..._workout!.exercises];
    final exercise = exercises[exerciseIndex];
    exercises[exerciseIndex] = exercise.copyWith(
      sets: [
        for (final set in exercise.sets)
          set.status == SetStatus.pending
              ? set.copyWith(
                  planned: PlannedSet(
                    weightKg: weight,
                    reps: set.planned.reps,
                    rpe: set.planned.rpe,
                  ),
                )
              : set,
      ],
    );
    _save(_workout!.copyWith(exercises: exercises));
  }

  Future<void> _requestEnd() async {
    final pending = _workout!.exercises
        .expand((exercise) => exercise.sets)
        .any((set) => set.status == SetStatus.pending);
    if (pending) {
      final action = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('还有未完成的组'),
          content: const Text('可以选择继续训练，或结束并保留未完成状态。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, 'continue'),
              child: const Text('继续训练'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'abandon'),
              child: const Text('放弃未完成部分'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, 'keep'),
              child: const Text('结束并保留'),
            ),
          ],
        ),
      );
      if (action == null || action == 'continue') return;
    }
    if (!mounted) return;

    final feeling = await showDialog<WorkoutFeeling>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('今天的训练感受如何？'),
        children: [
          for (final item in WorkoutFeeling.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, item),
              child: Text(item.label),
            ),
        ],
      ),
    );
    if (feeling == null || !mounted) return;
    final needsSupplement = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('是否需要补充？'),
        content: const Text('可以记录动作感受、疼痛或今天的其他情况。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('否'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('是'),
          ),
        ],
      ),
    );
    if (needsSupplement == null || !mounted) return;
    String? comment;
    if (needsSupplement) {
      final controller = TextEditingController();
      comment = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('补充训练感受'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLines: 4,
            decoration: const InputDecoration(hintText: '自由描述'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('保存'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (comment == null) return;
    }

    _save(
      _workout!.copyWith(
        status: WorkoutStatus.completed,
        completedAt: DateTime.now().toUtc(),
        feeling: feeling,
        comment: comment,
      ),
    );
    ref.invalidate(workoutBySessionProvider(widget.sessionId));
    if (mounted) Navigator.of(context).pop();
  }

  String _format(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({
    required this.exercise,
    required this.onSetChanged,
    required this.onComplete,
    required this.onSkip,
    required this.onReset,
    required this.onSkipExercise,
    required this.onAddSet,
  });

  final PerformedExercise exercise;
  final void Function(int index, PerformedSet set) onSetChanged;
  final ValueChanged<int> onComplete;
  final ValueChanged<int> onSkip;
  final ValueChanged<int> onReset;
  final VoidCallback onSkipExercise;
  final VoidCallback onAddSet;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    exercise.name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (!exercise.planned) const Chip(label: Text('额外')),
                TextButton(
                  onPressed: onSkipExercise,
                  child: const Text('跳过动作'),
                ),
              ],
            ),
            for (var index = 0; index < exercise.sets.length; index++)
              _SetRow(
                index: index,
                set: exercise.sets[index],
                onChanged: (value) => onSetChanged(index, value),
                onComplete: () => onComplete(index),
                onSkip: () => onSkip(index),
                onReset: () => onReset(index),
              ),
            TextButton.icon(
              onPressed: onAddSet,
              icon: const Icon(Icons.add),
              label: const Text('追加一组'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({
    required this.index,
    required this.set,
    required this.onChanged,
    required this.onComplete,
    required this.onSkip,
    required this.onReset,
  });

  final int index;
  final PerformedSet set;
  final ValueChanged<PerformedSet> onChanged;
  final VoidCallback onComplete;
  final VoidCallback onSkip;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final done = set.status == SetStatus.completed;
    final skipped = set.status == SetStatus.skipped;
    return Opacity(
      opacity: skipped ? 0.68 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.steel.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: done
              ? Border.all(color: Colors.green.withValues(alpha: 0.45))
              : skipped
              ? Border.all(color: AppColors.steel.withValues(alpha: 0.35))
              : null,
        ),
        child: Column(
          children: [
            Row(
              children: [
                Text(
                  '第${index + 1}组',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Text(
                  '计划 ${_format(set.planned.weightKg)} kg × ${set.planned.reps} @${_format(set.planned.rpe)}',
                  style: const TextStyle(color: AppColors.steel, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: _ActualNumberField(
                    value: set.actualWeightKg ?? set.planned.weightKg,
                    label: '重量 kg',
                    enabled: !done && !skipped,
                    onChanged: (value) =>
                        onChanged(set.copyWith(actualWeightKg: value)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _ActualNumberField(
                    value: (set.actualReps ?? set.planned.reps).toDouble(),
                    label: '次数',
                    enabled: !done && !skipped,
                    onChanged: (value) =>
                        onChanged(set.copyWith(actualReps: value.round())),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _RpeField(
                    value: set.actualRpe ?? set.planned.rpe,
                    enabled: !done && !skipped,
                    onChanged: (value) =>
                        onChanged(set.copyWith(actualRpe: value)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (done || skipped)
              Row(
                children: [
                  Icon(
                    done ? Icons.check_circle : Icons.redo,
                    size: 20,
                    color: done ? Colors.green : AppColors.steel,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    done ? '已完成' : '已跳过',
                    style: TextStyle(
                      color: done ? Colors.green : AppColors.steel,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  OutlinedButton.icon(
                    onPressed: onReset,
                    icon: const Icon(Icons.undo, size: 18),
                    label: const Text('取消'),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onSkip,
                      icon: const Icon(Icons.redo, size: 18),
                      label: const Text('跳过'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onComplete,
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('完成'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  String _format(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';
}

class _ActualNumberField extends StatelessWidget {
  const _ActualNumberField({
    required this.value,
    required this.label,
    required this.enabled,
    required this.onChanged,
  });

  final double value;
  final String label;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: value == value.roundToDouble()
          ? value.toInt().toString()
          : '$value',
      enabled: enabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 13,
        ),
      ),
      onChanged: (text) {
        final parsed = double.tryParse(text);
        if (parsed != null) onChanged(parsed);
      },
    );
  }
}

class _RpeField extends StatelessWidget {
  const _RpeField({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final double value;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final normalized = ((value * 2).round() / 2).clamp(5.0, 10.0);
    return DropdownButtonFormField<double>(
      initialValue: normalized,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'RPE',
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 13),
      ),
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      items: [
        for (var half = 10; half <= 20; half++)
          DropdownMenuItem(
            value: half / 2,
            child: Text(half.isEven ? '${half ~/ 2}' : '${half ~/ 2}.5'),
          ),
      ],
      onChanged: enabled
          ? (value) {
              if (value != null) onChanged(value);
            }
          : null,
    );
  }
}
