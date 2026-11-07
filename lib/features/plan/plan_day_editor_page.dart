import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/design/load_system.dart';
import 'plan_repository.dart';
import 'training_plan.dart';

class PlanDayEditorPage extends ConsumerStatefulWidget {
  const PlanDayEditorPage({
    super.key,
    required this.plan,
    required this.sessionId,
    this.candidate = false,
  });

  final TrainingPlan plan;
  final String sessionId;
  final bool candidate;

  @override
  ConsumerState<PlanDayEditorPage> createState() => _PlanDayEditorPageState();
}

class _PlanDayEditorPageState extends ConsumerState<PlanDayEditorPage> {
  late PlanSession _session;
  bool _saving = false;

  bool get _locked =>
      !widget.candidate &&
      !_session.date.isAfter(
        DateTime.now().subtract(const Duration(seconds: 1)),
      );

  @override
  void initState() {
    super.initState();
    _session = widget.plan.sessions.firstWhere(
      (session) => session.id == widget.sessionId,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_locked ? '训练内容' : '修改训练日')),
      body: ListView(
        padding: appPagePadding(context),
        children: [
          if (_locked)
            const Card(
              child: ListTile(
                leading: Icon(Icons.lock_outline),
                title: Text('该训练日已开始，计划内容已锁定'),
              ),
            ),
          for (var index = 0; index < _session.exercises.length; index++)
            _ExerciseEditor(
              exercise: _session.exercises[index],
              index: index,
              locked: _locked,
              onChanged: (exercise) {
                final exercises = [..._session.exercises];
                exercises[index] = exercise;
                setState(
                  () => _session = _session.copyWith(exercises: exercises),
                );
              },
              onDelete: () {
                final exercises = [..._session.exercises]..removeAt(index);
                setState(
                  () => _session = _session.copyWith(exercises: exercises),
                );
              },
              onMoveUp: index == 0
                  ? null
                  : () {
                      final exercises = [..._session.exercises];
                      final item = exercises.removeAt(index);
                      exercises.insert(index - 1, item);
                      setState(
                        () =>
                            _session = _session.copyWith(exercises: exercises),
                      );
                    },
              onMoveDown: index == _session.exercises.length - 1
                  ? null
                  : () {
                      final exercises = [..._session.exercises];
                      final item = exercises.removeAt(index);
                      exercises.insert(index + 1, item);
                      setState(
                        () =>
                            _session = _session.copyWith(exercises: exercises),
                      );
                    },
            ),
          if (!_locked) ...[
            OutlinedButton.icon(
              onPressed: _addExercise,
              icon: const Icon(Icons.add),
              label: const Text('添加动作'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? '保存中…' : '完成修改'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _addExercise() async {
    final name = TextEditingController();
    var type = LiftType.accessory;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('添加动作'),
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
                decoration: const InputDecoration(labelText: '动作类型'),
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
    if (result == true && name.text.trim().isNotEmpty) {
      setState(() {
        _session = _session.copyWith(
          exercises: [
            ..._session.exercises,
            PlanExercise(
              id: const Uuid().v4(),
              name: name.text.trim(),
              type: type,
              sets: const [PlannedSet(weightKg: 20, reps: 8, rpe: 7)],
            ),
          ],
        );
      });
    }
    name.dispose();
  }

  Future<void> _save() async {
    for (final exercise in _session.exercises) {
      if (exercise.name.trim().isEmpty ||
          exercise.sets.isEmpty ||
          exercise.sets.any(
            (set) =>
                set.weightKg < 0 ||
                set.reps <= 0 ||
                set.rpe < 1 ||
                set.rpe > 10,
          )) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('请填写有效的动作、重量、次数和RPE')));
        return;
      }
    }
    setState(() => _saving = true);
    try {
      final sessions = [
        for (final session in widget.plan.sessions)
          session.id == _session.id ? _session : session,
      ];
      final repository = ref.read(planRepositoryProvider);
      final updated = widget.plan.copyWith(sessions: sessions);
      if (widget.candidate) {
        repository.saveCandidate(updated);
        ref.invalidate(candidatePlanProvider);
      } else {
        await repository.updatePlan(updated);
        ref.invalidate(activePlanProvider);
      }
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _ExerciseEditor extends StatelessWidget {
  const _ExerciseEditor({
    required this.exercise,
    required this.index,
    required this.locked,
    required this.onChanged,
    required this.onDelete,
    required this.onMoveUp,
    required this.onMoveDown,
  });

  final PlanExercise exercise;
  final int index;
  final bool locked;
  final ValueChanged<PlanExercise> onChanged;
  final VoidCallback onDelete;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: ValueKey('name-${exercise.id}'),
                    initialValue: exercise.name,
                    readOnly: locked,
                    decoration: const InputDecoration(labelText: '动作名称'),
                    onChanged: (value) =>
                        onChanged(exercise.copyWith(name: value)),
                  ),
                ),
                if (!locked) ...[
                  IconButton(
                    onPressed: onMoveUp,
                    icon: const Icon(Icons.arrow_upward),
                  ),
                  IconButton(
                    onPressed: onMoveDown,
                    icon: const Icon(Icons.arrow_downward),
                  ),
                  IconButton(
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            for (var setIndex = 0; setIndex < exercise.sets.length; setIndex++)
              Padding(
                key: ValueKey('${exercise.id}-$setIndex'),
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(width: 30, child: Text('${setIndex + 1}')),
                    Expanded(
                      child: _NumberField(
                        key: ValueKey('weight-${exercise.id}-$setIndex'),
                        value: exercise.sets[setIndex].weightKg,
                        label: 'kg',
                        enabled: !locked,
                        onChanged: (value) {
                          final sets = [...exercise.sets];
                          sets[setIndex] = PlannedSet(
                            weightKg: value,
                            reps: sets[setIndex].reps,
                            rpe: sets[setIndex].rpe,
                          );
                          onChanged(exercise.copyWith(sets: sets));
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NumberField(
                        key: ValueKey('reps-${exercise.id}-$setIndex'),
                        value: exercise.sets[setIndex].reps.toDouble(),
                        label: '次数',
                        enabled: !locked,
                        onChanged: (value) {
                          final sets = [...exercise.sets];
                          sets[setIndex] = PlannedSet(
                            weightKg: sets[setIndex].weightKg,
                            reps: value.round(),
                            rpe: sets[setIndex].rpe,
                          );
                          onChanged(exercise.copyWith(sets: sets));
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NumberField(
                        key: ValueKey('rpe-${exercise.id}-$setIndex'),
                        value: exercise.sets[setIndex].rpe,
                        label: 'RPE',
                        enabled: !locked,
                        onChanged: (value) {
                          final sets = [...exercise.sets];
                          sets[setIndex] = PlannedSet(
                            weightKg: sets[setIndex].weightKg,
                            reps: sets[setIndex].reps,
                            rpe: value,
                          );
                          onChanged(exercise.copyWith(sets: sets));
                        },
                      ),
                    ),
                    if (!locked)
                      IconButton(
                        onPressed: () {
                          final sets = [...exercise.sets]..removeAt(setIndex);
                          onChanged(exercise.copyWith(sets: sets));
                        },
                        icon: const Icon(Icons.close, size: 18),
                      ),
                  ],
                ),
              ),
            if (!locked)
              TextButton.icon(
                onPressed: () {
                  final last = exercise.sets.isEmpty
                      ? const PlannedSet(weightKg: 20, reps: 8, rpe: 7)
                      : exercise.sets.last;
                  onChanged(exercise.copyWith(sets: [...exercise.sets, last]));
                },
                icon: const Icon(Icons.add),
                label: const Text('添加一组'),
              ),
          ],
        ),
      ),
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    super.key,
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
          : value.toString(),
      enabled: enabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: (text) {
        final parsed = double.tryParse(text);
        if (parsed != null) onChanged(parsed);
      },
    );
  }
}
