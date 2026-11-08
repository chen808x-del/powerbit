import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/design/load_system.dart';
import '../../core/format/weight_unit.dart';
import '../../core/format/weight_unit_provider.dart';
import '../../core/theme/app_theme.dart';
import '../workout/workout_keypad.dart';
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
  _PlanTarget? _target;
  String _buffer = '';
  bool _fresh = false;

  bool get _locked =>
      !widget.candidate &&
      !_session.date.isAfter(
        DateTime.now().subtract(const Duration(seconds: 1)),
      );

  WeightUnit get _unit => ref.watch(weightUnitProvider);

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
      bottomNavigationBar: _target == null || _locked
          ? null
          : NumericKeypad(
              unitLabel: _target!.field == _PlanField.rpe ? 'RPE' : _unit.label,
              onDigit: _appendDigit,
              onDecimal: _appendDecimal,
              onBackspace: _backspace,
              onDone: _closeKeypad,
            ),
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
              unit: _unit,
              locked: _locked,
              activeTarget: _target,
              editBuffer: _buffer,
              onSelectValue: (setIndex, field) =>
                  _selectValue(index, setIndex, field),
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

  void _selectValue(int exerciseIndex, int setIndex, _PlanField field) {
    if (_target != null) _applyBuffer();
    final set = _session.exercises[exerciseIndex].sets[setIndex];
    setState(() {
      _target = _PlanTarget(
        exerciseIndex: exerciseIndex,
        setIndex: setIndex,
        field: field,
      );
      _buffer = switch (field) {
        _PlanField.weight => formatWeightValue(set.weightKg, _unit),
        _PlanField.reps => '${set.reps}',
        _PlanField.rpe => _trimRpe(set.rpe),
      };
      _fresh = true;
    });
  }

  void _appendDigit(String digit) {
    if (_target == null) return;
    setState(() {
      if (_fresh) {
        _buffer = digit;
        _fresh = false;
      } else {
        _buffer = _buffer == '0' ? digit : '$_buffer$digit';
      }
      _applyBuffer();
    });
  }

  void _appendDecimal() {
    if (_target == null || _buffer.contains('.')) return;
    setState(() {
      _buffer = _fresh || _buffer.isEmpty ? '0.' : '$_buffer.';
      _fresh = false;
    });
  }

  void _backspace() {
    if (_target == null) return;
    setState(() {
      if (_fresh) {
        _buffer = '';
        _fresh = false;
      } else if (_buffer.isNotEmpty) {
        _buffer = _buffer.substring(0, _buffer.length - 1);
      }
      _applyBuffer();
    });
  }

  void _applyBuffer() {
    final target = _target;
    if (target == null) return;
    final typed = double.tryParse(_buffer);
    if (typed == null) return;
    final exercise = _session.exercises[target.exerciseIndex];
    final sets = [...exercise.sets];
    final current = sets[target.setIndex];
    sets[target.setIndex] = switch (target.field) {
      _PlanField.weight => PlannedSet(
        weightKg: typedWeightToKilograms(typed, _unit),
        reps: current.reps,
        rpe: current.rpe,
      ),
      _PlanField.reps => PlannedSet(
        weightKg: current.weightKg,
        reps: typed.round(),
        rpe: current.rpe,
      ),
      _PlanField.rpe => PlannedSet(
        weightKg: current.weightKg,
        reps: current.reps,
        rpe: typed.clamp(1, 10).toDouble(),
      ),
    };
    final exercises = [..._session.exercises];
    exercises[target.exerciseIndex] = exercise.copyWith(sets: sets);
    setState(() => _session = _session.copyWith(exercises: exercises));
  }

  void _closeKeypad() {
    _applyBuffer();
    setState(() {
      _target = null;
      _buffer = '';
      _fresh = false;
    });
  }
}

enum _PlanField { weight, reps, rpe }

class _PlanTarget {
  const _PlanTarget({
    required this.exerciseIndex,
    required this.setIndex,
    required this.field,
  });

  final int exerciseIndex;
  final int setIndex;
  final _PlanField field;

  bool matches(int exercise, int set, _PlanField value) =>
      exerciseIndex == exercise && setIndex == set && field == value;
}

String _trimRpe(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';

class _ExerciseEditor extends StatelessWidget {
  const _ExerciseEditor({
    required this.exercise,
    required this.index,
    required this.unit,
    required this.locked,
    required this.activeTarget,
    required this.editBuffer,
    required this.onSelectValue,
    required this.onChanged,
    required this.onDelete,
    required this.onMoveUp,
    required this.onMoveDown,
  });

  final PlanExercise exercise;
  final int index;
  final WeightUnit unit;
  final bool locked;
  final _PlanTarget? activeTarget;
  final String editBuffer;
  final void Function(int setIndex, _PlanField field) onSelectValue;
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
                      child: _PlanValueCell(
                        key: ValueKey('weight-${exercise.id}-$setIndex'),
                        label: unit.label,
                        value: formatWeightValue(
                          exercise.sets[setIndex].weightKg,
                          unit,
                        ),
                        active:
                            activeTarget?.matches(
                              index,
                              setIndex,
                              _PlanField.weight,
                            ) ??
                            false,
                        editBuffer: editBuffer,
                        enabled: !locked,
                        onTap: () => onSelectValue(setIndex, _PlanField.weight),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _PlanValueCell(
                        key: ValueKey('reps-${exercise.id}-$setIndex'),
                        label: '次数',
                        value: '${exercise.sets[setIndex].reps}',
                        active:
                            activeTarget?.matches(
                              index,
                              setIndex,
                              _PlanField.reps,
                            ) ??
                            false,
                        editBuffer: editBuffer,
                        enabled: !locked,
                        onTap: () => onSelectValue(setIndex, _PlanField.reps),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _PlanValueCell(
                        key: ValueKey('rpe-${exercise.id}-$setIndex'),
                        label: 'RPE',
                        value: _trimRpe(exercise.sets[setIndex].rpe),
                        active:
                            activeTarget?.matches(
                              index,
                              setIndex,
                              _PlanField.rpe,
                            ) ??
                            false,
                        editBuffer: editBuffer,
                        enabled: !locked,
                        onTap: () => onSelectValue(setIndex, _PlanField.rpe),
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

class _PlanValueCell extends StatelessWidget {
  const _PlanValueCell({
    super.key,
    required this.label,
    required this.value,
    required this.active,
    required this.editBuffer,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool active;
  final String editBuffer;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = active ? editBuffer : value;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: enabled ? onTap : null,
      child: Container(
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.surface : AppColors.chalk,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? AppColors.plateBlue : AppColors.surfaceMuted,
            width: active ? 1.6 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: AppType.dataSmall.copyWith(color: AppColors.steel),
            ),
            Text(
              text.isEmpty ? '0' : text,
              style: AppType.data.copyWith(
                color: active ? AppColors.plateBlue : AppColors.carbon,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
