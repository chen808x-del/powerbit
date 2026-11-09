import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/design/load_system.dart';
import '../../core/design/metric_value_cell.dart';
import '../../core/format/common_exercises.dart';
import '../../core/format/weight_unit.dart';
import '../../core/format/weight_unit_provider.dart';
import '../../core/theme/app_theme.dart';
import '../plan/training_plan.dart';
import 'workout_day_status.dart';
import 'workout_keypad.dart';
import 'workout_log.dart';
import 'workout_page.dart';
import 'workout_repository.dart';

/// Keeps and edits an existing workout log.
///
/// Numbers are typed on the in-app keypad, text stays on the phone keyboard,
/// and a day that is still ahead cannot be marked as finished.
class WorkoutCorrectionPage extends ConsumerStatefulWidget {
  const WorkoutCorrectionPage({
    super.key,
    required this.workout,
    this.planExerciseNames = const [],
  });

  final WorkoutLog workout;

  /// Exercise names from the plan session behind this workout, offered first.
  final List<String> planExerciseNames;

  @override
  ConsumerState<WorkoutCorrectionPage> createState() =>
      _WorkoutCorrectionPageState();
}

enum _CorrectionField { weight, reps, rpe }

class _CorrectionTarget {
  const _CorrectionTarget({
    required this.exerciseIndex,
    required this.setIndex,
    required this.field,
  });

  final int exerciseIndex;
  final int setIndex;
  final _CorrectionField field;

  bool matches(int exerciseIndex, int setIndex, _CorrectionField field) =>
      this.exerciseIndex == exerciseIndex &&
      this.setIndex == setIndex &&
      this.field == field;
}

class _WorkoutCorrectionPageState extends ConsumerState<WorkoutCorrectionPage> {
  late WorkoutLog _workout = widget.workout;
  late final TextEditingController _comment = TextEditingController(
    text: widget.workout.comment ?? '',
  );
  _CorrectionTarget? _target;
  String _buffer = '';
  bool _fresh = false;
  bool _saving = false;
  Timer? _restTimer;
  int _restRemainingSeconds = 0;

  WeightUnit get _unit => ref.read(weightUnitProvider);

  bool get _locked => !workoutCanEditSets(_workout);

  @override
  void dispose() {
    _restTimer?.cancel();
    _comment.dispose();
    super.dispose();
  }

  _CorrectionTarget? get _activeTarget {
    final target = _target;
    if (target == null) return null;
    if (target.exerciseIndex >= _workout.exercises.length) return null;
    final sets = _workout.exercises[target.exerciseIndex].sets;
    if (target.setIndex >= sets.length) return null;
    return target;
  }

  void _updateWorkout(WorkoutLog next) {
    setState(() => _workout = next);
  }

  void _updateExercise(int index, PerformedExercise exercise) {
    final exercises = [..._workout.exercises];
    exercises[index] = exercise;
    _updateWorkout(_workout.copyWith(exercises: exercises));
  }

  void _selectValue(int exerciseIndex, int setIndex, _CorrectionField field) {
    if (_locked) {
      _showFutureNotice();
      return;
    }
    _commitBuffer();
    final set = _workout.exercises[exerciseIndex].sets[setIndex];
    final value = switch (field) {
      _CorrectionField.weight => set.actualWeightKg ?? set.planned.weightKg,
      _CorrectionField.reps => (set.actualReps ?? set.planned.reps).toDouble(),
      _CorrectionField.rpe => set.actualRpe ?? set.planned.rpe,
    };
    setState(() {
      _target = _CorrectionTarget(
        exerciseIndex: exerciseIndex,
        setIndex: setIndex,
        field: field,
      );
      _buffer = field == _CorrectionField.reps
          ? value.round().toString()
          : field == _CorrectionField.weight
          ? formatWeightValue(value, _unit)
          : formatMetricValue(value);
      _fresh = true;
    });
  }

  void _appendDigit(String digit) {
    setState(() {
      _buffer = _fresh ? digit : '$_buffer$digit';
      _fresh = false;
    });
  }

  void _appendDecimal() {
    setState(() {
      if (_fresh || _buffer.isEmpty) {
        _buffer = '0.';
      } else if (!_buffer.contains('.')) {
        _buffer = '$_buffer.';
      }
      _fresh = false;
    });
  }

  void _backspace() {
    setState(() {
      if (_fresh) {
        _buffer = '';
        _fresh = false;
      } else if (_buffer.isNotEmpty) {
        _buffer = _buffer.substring(0, _buffer.length - 1);
      }
    });
  }

  void _applyBuffer() {
    final target = _activeTarget;
    if (target == null) return;
    final typed = double.tryParse(_buffer);
    if (typed == null) return;
    final exercise = _workout.exercises[target.exerciseIndex];
    final set = exercise.sets[target.setIndex];
    final updated = switch (target.field) {
      _CorrectionField.weight => set.copyWith(
        actualWeightKg: typedWeightToKilograms(typed, _unit),
      ),
      _CorrectionField.reps => set.copyWith(actualReps: typed.round()),
      _CorrectionField.rpe => set.copyWith(actualRpe: typed.clamp(1, 10)),
    };
    final sets = [...exercise.sets];
    sets[target.setIndex] = updated;
    _updateExercise(target.exerciseIndex, exercise.copyWith(sets: sets));
  }

  void _commitBuffer() {
    if (_activeTarget == null) return;
    _applyBuffer();
    setState(() {
      _target = null;
      _buffer = '';
      _fresh = false;
    });
  }

  void _closeKeypad() {
    _commitBuffer();
    FocusScope.of(context).unfocus();
  }

  Future<void> _chooseRpe(int exerciseIndex, int setIndex) async {
    if (_locked) {
      _showFutureNotice();
      return;
    }
    FocusScope.of(context).unfocus();
    final exercise = _workout.exercises[exerciseIndex];
    final set = exercise.sets[setIndex];
    final picked = await showRpeSheet(
      context,
      set.actualRpe ?? set.planned.rpe,
    );
    if (picked == null || !mounted) return;
    final sets = [...exercise.sets];
    sets[setIndex] = set.copyWith(actualRpe: picked);
    _updateExercise(exerciseIndex, exercise.copyWith(sets: sets));
  }

  void _toggleSet(int exerciseIndex, int setIndex) {
    if (_locked) {
      _showFutureNotice();
      return;
    }
    _commitBuffer();
    final exercise = _workout.exercises[exerciseIndex];
    final set = exercise.sets[setIndex];
    final sets = [...exercise.sets];
    final completed = set.status != SetStatus.completed;
    sets[setIndex] = completed
        ? set.copyWith(status: SetStatus.completed)
        : set.copyWith(status: SetStatus.pending);
    _updateExercise(exerciseIndex, exercise.copyWith(sets: sets));
    if (completed && set.isWorking) _startRestTimer(exercise.restSeconds);
  }

  void _startRestTimer(int seconds) {
    _restTimer?.cancel();
    setState(() => _restRemainingSeconds = seconds);
    _restTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_restRemainingSeconds <= 1) {
        timer.cancel();
        setState(() => _restRemainingSeconds = 0);
      } else {
        setState(() => _restRemainingSeconds--);
      }
    });
  }

  void _stopRestTimer() {
    _restTimer?.cancel();
    setState(() => _restRemainingSeconds = 0);
  }

  void _showFutureNotice() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('训练还没开始哦，不能完成')));
  }

  void _addSet(int exerciseIndex) {
    if (_locked) return;
    _commitBuffer();
    final exercise = _workout.exercises[exerciseIndex];
    final last = exercise.sets.isEmpty ? null : exercise.sets.last;
    final planned =
        last?.planned ?? const PlannedSet(weightKg: 20, reps: 8, rpe: 8);
    final added = PerformedSet(
      planned: planned,
      actualWeightKg: last?.actualWeightKg,
      actualReps: last?.actualReps,
      actualRpe: last?.actualRpe,
      wasAdded: true,
    );
    _updateExercise(
      exerciseIndex,
      exercise.copyWith(sets: [...exercise.sets, added]),
    );
  }

  void _deleteSet(int exerciseIndex, int setIndex) {
    _commitBuffer();
    final exercise = _workout.exercises[exerciseIndex];
    final sets = [...exercise.sets]..removeAt(setIndex);
    final exercises = [..._workout.exercises];
    if (sets.isEmpty) {
      exercises.removeAt(exerciseIndex);
    } else {
      exercises[exerciseIndex] = exercise.copyWith(sets: sets);
    }
    _updateWorkout(_workout.copyWith(exercises: exercises));
  }

  void _deleteExercise(int exerciseIndex) {
    _commitBuffer();
    final exercises = [..._workout.exercises]..removeAt(exerciseIndex);
    _updateWorkout(_workout.copyWith(exercises: exercises));
  }

  Future<void> _addExercise() async {
    if (_locked) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _ExercisePickerSheet(
        planNames: widget.planExerciseNames,
        currentNames: _workout.exercises
            .map((exercise) => exercise.name)
            .toList(),
      ),
    );
    if (picked == null || !mounted) return;
    var name = picked;
    final trimmed = picked.trim();
    if (trimmed == customExerciseLabel) {
      final custom = await _askCustomName();
      if (custom == null || !mounted) return;
      name = custom;
    }
    name = name.trim();
    if (name.isEmpty) return;
    _commitBuffer();
    final exercise = PerformedExercise(
      id: const Uuid().v4(),
      name: name,
      type: liftTypeForName(name),
      planned: false,
      sets: const [
        PerformedSet(
          planned: PlannedSet(weightKg: 20, reps: 8, rpe: 8),
          wasAdded: true,
        ),
      ],
    );
    _updateWorkout(
      _workout.copyWith(exercises: [..._workout.exercises, exercise]),
    );
  }

  Future<String?> _askCustomName() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('自定义动作'),
        content: TextField(
          key: const ValueKey('correction-custom-name'),
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(hintText: '输入动作名称'),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('添加'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unit = ref.watch(weightUnitProvider);
    final active = _activeTarget;
    return PopScope(
      canPop: active == null,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _closeKeypad();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('纠正训练记录')),
        body: Stack(
          children: [
            ListView(
              padding: appPagePadding(context),
              children: [
                if (_locked)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      '训练还没开始，暂时只能填写数据，到当天才能勾选完成。',
                      style: AppType.dataSmall.copyWith(color: AppColors.steel),
                    ),
                  ),
                for (
                  var exerciseIndex = 0;
                  exerciseIndex < _workout.exercises.length;
                  exerciseIndex++
                )
                  _CorrectExercise(
                    exerciseIndex: exerciseIndex,
                    exercise: _workout.exercises[exerciseIndex],
                    unit: unit,
                    activeTarget: active,
                    editBuffer: _buffer,
                    selectable: !_locked,
                    onSelectValue: (setIndex, field) =>
                        _selectValue(exerciseIndex, setIndex, field),
                    onToggleSet: (setIndex) =>
                        _toggleSet(exerciseIndex, setIndex),
                    onSetRpe: (setIndex) => _chooseRpe(exerciseIndex, setIndex),
                    onAddSet: () => _addSet(exerciseIndex),
                    onDeleteSet: (setIndex) =>
                        _deleteSet(exerciseIndex, setIndex),
                    onDeleteExercise: () => _deleteExercise(exerciseIndex),
                    onNotesChanged: (value) => _updateExercise(
                      exerciseIndex,
                      _workout.exercises[exerciseIndex].copyWith(notes: value),
                    ),
                  ),
                if (_workout.exercises.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      '还没有动作，点下方按钮添加。',
                      textAlign: TextAlign.center,
                      style: AppType.dataSmall.copyWith(color: AppColors.steel),
                    ),
                  ),
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  key: const ValueKey('correction-add-exercise'),
                  onPressed: _locked ? null : _addExercise,
                  icon: const Icon(Icons.add),
                  label: const Text('添加动作'),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<WorkoutFeeling>(
                  initialValue: _workout.feeling,
                  decoration: const InputDecoration(labelText: '训练感受'),
                  items: WorkoutFeeling.values
                      .map(
                        (item) => DropdownMenuItem(
                          value: item,
                          child: Text(item.label),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      _updateWorkout(_workout.copyWith(feeling: value));
                    }
                  },
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _comment,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: '补充感受'),
                  onChanged: (value) {
                    _workout = _workout.copyWith(comment: value);
                  },
                ),
                const SizedBox(height: 20),
                FilledButton(
                  key: const ValueKey('correction-save'),
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? '保存中…' : '保存纠正'),
                ),
              ],
            ),
            if (_restRemainingSeconds > 0)
              Positioned(
                right: 18,
                bottom: 18,
                child: GestureDetector(
                  key: const ValueKey('correction-rest-bubble'),
                  onTap: _stopRestTimer,
                  child: _CorrectionRestBubble(seconds: _restRemainingSeconds),
                ),
              ),
          ],
        ),
        bottomNavigationBar: active == null
            ? null
            : NumericKeypad(
                unitLabel: active.field == _CorrectionField.reps
                    ? '次'
                    : active.field == _CorrectionField.rpe
                    ? 'RPE'
                    : unit.label,
                onDigit: _appendDigit,
                onDecimal: _appendDecimal,
                onBackspace: _backspace,
                onDone: _closeKeypad,
              ),
      ),
    );
  }

  Future<void> _save() async {
    _commitBuffer();
    setState(() => _saving = true);
    try {
      ref.read(workoutRepositoryProvider).save(_workout);
      ref.invalidate(workoutByIdProvider(_workout.id));
      ref.invalidate(workoutLogsProvider);
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _CorrectExercise extends StatelessWidget {
  const _CorrectExercise({
    required this.exerciseIndex,
    required this.exercise,
    required this.unit,
    required this.activeTarget,
    required this.editBuffer,
    required this.selectable,
    required this.onSelectValue,
    required this.onToggleSet,
    required this.onSetRpe,
    required this.onAddSet,
    required this.onDeleteSet,
    required this.onDeleteExercise,
    required this.onNotesChanged,
  });

  final int exerciseIndex;
  final PerformedExercise exercise;
  final WeightUnit unit;
  final _CorrectionTarget? activeTarget;
  final String editBuffer;
  final bool selectable;
  final void Function(int setIndex, _CorrectionField field) onSelectValue;
  final ValueChanged<int> onToggleSet;
  final ValueChanged<int> onSetRpe;
  final VoidCallback onAddSet;
  final ValueChanged<int> onDeleteSet;
  final VoidCallback onDeleteExercise;
  final ValueChanged<String> onNotesChanged;

  bool _isActive(int setIndex, _CorrectionField field) =>
      activeTarget?.matches(exerciseIndex, setIndex, field) ?? false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.surfaceMuted),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    exercise.name,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.carbon,
                    ),
                  ),
                ),
                IconButton(
                  key: ValueKey('correction-delete-exercise-$exerciseIndex'),
                  tooltip: '删除动作',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDeleteExercise,
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: AppColors.collarRed,
                  ),
                ),
              ],
            ),
            _CorrectNotes(notes: exercise.notes, onChanged: onNotesChanged),
            const SizedBox(height: 8),
            for (var index = 0; index < exercise.sets.length; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 44,
                      child: Column(
                        children: [
                          Text(
                            exercise.sets[index].isWarmup
                                ? '热'
                                : '${index + 1}',
                            style: AppType.data.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: exercise.sets[index].isWarmup
                                  ? AppColors.collarRed
                                  : AppColors.carbon,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: MetricValueCell(
                        label: unit.label,
                        text: formatWeightValue(
                          exercise.sets[index].actualWeightKg ??
                              exercise.sets[index].planned.weightKg,
                          unit,
                        ),
                        active: _isActive(index, _CorrectionField.weight),
                        editBuffer: editBuffer,
                        onTap: selectable
                            ? () =>
                                  onSelectValue(index, _CorrectionField.weight)
                            : null,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: MetricValueCell(
                        label: '次',
                        text:
                            (exercise.sets[index].actualReps ??
                                    exercise.sets[index].planned.reps)
                                .toString(),
                        active: _isActive(index, _CorrectionField.reps),
                        editBuffer: editBuffer,
                        onTap: selectable
                            ? () => onSelectValue(index, _CorrectionField.reps)
                            : null,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: MetricValueCell(
                        label: 'RPE',
                        text: formatMetricValue(
                          exercise.sets[index].actualRpe ??
                              exercise.sets[index].planned.rpe,
                        ),
                        active: _isActive(index, _CorrectionField.rpe),
                        editBuffer: editBuffer,
                        onTap: selectable ? () => onSetRpe(index) : null,
                      ),
                    ),
                    IconButton(
                      key: ValueKey('correction-toggle-$index'),
                      tooltip: '完成本组',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onToggleSet(index),
                      icon: Icon(
                        exercise.sets[index].status == SetStatus.completed
                            ? Icons.check_circle
                            : Icons.check_circle_outline,
                        color:
                            exercise.sets[index].status == SetStatus.completed
                            ? AppColors.plateGreen
                            : AppColors.steel,
                      ),
                    ),
                    IconButton(
                      key: ValueKey('correction-delete-set-$index'),
                      tooltip: '删除本组',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onDeleteSet(index),
                      icon: const Icon(
                        Icons.close,
                        size: 20,
                        color: AppColors.steel,
                      ),
                    ),
                  ],
                ),
              ),
            TextButton.icon(
              key: const ValueKey('correction-add-set'),
              onPressed: onAddSet,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('加一组'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Same compact countdown the workout page shows after a set is ticked.
class _CorrectionRestBubble extends StatelessWidget {
  const _CorrectionRestBubble({required this.seconds});

  final int seconds;

  @override
  Widget build(BuildContext context) {
    final label =
        '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
    return Material(
      color: AppColors.surface,
      elevation: 3,
      shape: const CircleBorder(),
      child: SizedBox(
        key: const ValueKey('correction-rest-bubble-surface'),
        width: 70,
        height: 70,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              '组间休息',
              style: TextStyle(fontSize: 10, color: AppColors.steel),
            ),
            Text(
              label,
              key: const ValueKey('correction-rest-clock'),
              style: AppType.data.copyWith(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.carbon,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Notes stay hidden behind a pencil so a set row never turns into a form.
class _CorrectNotes extends StatefulWidget {
  const _CorrectNotes({required this.notes, required this.onChanged});

  final String notes;
  final ValueChanged<String> onChanged;

  @override
  State<_CorrectNotes> createState() => _CorrectNotesState();
}

class _CorrectNotesState extends State<_CorrectNotes> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.notes,
  );
  bool _editing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _commit() {
    setState(() => _editing = false);
    widget.onChanged(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    if (_editing) {
      return Row(
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('correction-notes-field'),
              controller: _controller,
              autofocus: true,
              maxLength: 80,
              decoration: const InputDecoration(
                isDense: true,
                hintText: '输入动作备注',
                counterText: '',
              ),
              onTapOutside: (_) => _commit(),
            ),
          ),
          IconButton(
            key: const ValueKey('correction-notes-done'),
            tooltip: '完成备注',
            onPressed: _commit,
            icon: const Icon(Icons.check, color: AppColors.plateGreen),
          ),
        ],
      );
    }
    final hasNotes = widget.notes.isNotEmpty;
    return InkWell(
      key: const ValueKey('correction-notes-summary'),
      onTap: () => setState(() => _editing = true),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(
                hasNotes ? widget.notes : '点击输入动作备注',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppType.dataSmall.copyWith(
                  color: hasNotes ? AppColors.carbon : AppColors.steel,
                ),
              ),
            ),
            const Icon(Icons.edit_outlined, size: 16, color: AppColors.steel),
          ],
        ),
      ),
    );
  }
}

class _ExercisePickerSheet extends StatelessWidget {
  const _ExercisePickerSheet({
    required this.planNames,
    required this.currentNames,
  });

  final List<String> planNames;
  final List<String> currentNames;

  @override
  Widget build(BuildContext context) {
    final options = <String>{
      ...planNames.where((name) => name.trim().isNotEmpty),
      ...commonExercises,
    }.where((name) => !currentNames.contains(name)).toList();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '选择动作',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final name in options)
                      ListTile(
                        key: ValueKey('exercise-option-$name'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(name),
                        onTap: () => Navigator.pop(context, name),
                      ),
                    ListTile(
                      key: const ValueKey('exercise-option-custom'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.edit_outlined, size: 18),
                      title: const Text(customExerciseLabel),
                      onTap: () => Navigator.pop(context, customExerciseLabel),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
