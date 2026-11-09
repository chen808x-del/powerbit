import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/design/metric_cell.dart';
import '../../core/format/weight_unit.dart';
import '../../core/format/weight_unit_provider.dart';
import '../../core/theme/app_theme.dart';
import '../ai/plan_generation_service.dart';
import '../plan/plan_repository.dart';
import '../plan/training_plan.dart';
import 'workout_day_status.dart';
import 'workout_keypad.dart';
import 'workout_log.dart';
import 'workout_repository.dart';

class WorkoutPage extends ConsumerStatefulWidget {
  const WorkoutPage({super.key, this.sessionId, this.workoutId})
    : assert(
        sessionId != null || workoutId != null,
        'WorkoutPage needs a sessionId or a workoutId',
      );

  /// Plan session to start or resume.
  final String? sessionId;

  /// Existing workout record, used for journal-created blank workouts.
  final String? workoutId;

  @override
  ConsumerState<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends ConsumerState<WorkoutPage> {
  WorkoutLog? _workout;
  PlanSession? _session;
  final _titleController = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _editingTitle = false;
  final Set<String> _expandedExerciseIds = {};
  Timer? _elapsedTimer;
  Timer? _restTimer;
  DateTime _clock = DateTime.now();
  int _restRemainingSeconds = 0;
  int _restTotalSeconds = 0;
  Offset? _restBubbleOffset;
  bool _restOverlayOpen = false;
  _SetTarget? _target;
  String _editBuffer = '';
  bool _bufferFresh = false;
  bool _keypadVisible = false;

  @override
  void initState() {
    super.initState();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _clock = DateTime.now());
    });
    Future<void>.microtask(_load);
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _restTimer?.cancel();
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final workoutId = widget.workoutId;
      if (workoutId != null) {
        final workout = await ref
            .read(workoutRepositoryProvider)
            .findById(workoutId);
        if (workout == null) throw StateError('找不到这次训练');
        final plan = await ref.read(activePlanProvider.future);
        PlanSession? session;
        for (final item in plan?.sessions ?? const <PlanSession>[]) {
          if (item.id == workout.sessionId) {
            session = item;
            break;
          }
        }
        if (!mounted) return;
        setState(() {
          _session = session;
          _workout = workout;
          _titleController.text = workout.title;
        });
        return;
      }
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
        _session = session;
        _workout = workout;
        _titleController.text = workout.title;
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
    if (_workout == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final canFinish = workoutCanFinish(
      _workout!,
      hasPlannedSession: _session != null,
    );
    final scaffold = PopScope(
      canPop: !_keypadVisible && !_restOverlayOpen,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_restOverlayOpen) {
          setState(() => _restOverlayOpen = false);
          return;
        }
        if (_keypadVisible) _closeKeypad();
      },
      child: Scaffold(
        backgroundColor: _WorkoutColors.background,
        body: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              Column(
                children: [
                  _WorkoutHeader(
                    elapsed: _formatElapsed(_workout!.elapsedAt(_clock)),
                    timerRunning: _workout!.timerRunningSince != null,
                    editingTitle: _editingTitle,
                    titleController: _titleController,
                    canFinish: canFinish,
                    onToggleTimer: _toggleTrainingTimer,
                    onEditTitle: () => setState(() => _editingTitle = true),
                    onFinishTitle: _finishTitleEditing,
                    onTitleSubmitted: (_) => _finishTitleEditing(),
                    onBack: canFinish ? _requestEnd : _leaveWorkout,
                  ),
                  Expanded(child: _buildOverview()),
                  if (_keypadVisible)
                    WorkoutKeypad(
                      unit: ref.watch(weightUnitProvider),
                      isWarmup: _activeSet?.isWarmup ?? false,
                      actionsEnabled: _activeSet != null,
                      onDigit: _appendDigit,
                      onDecimal: _appendDecimal,
                      onBackspace: _backspace,
                      onAction: _handleKeypadAction,
                      onDone: _closeKeypad,
                    )
                  else
                    _WorkoutBottomBar(
                      onMinimize: _minimize,
                      onAddExercise: _busy ? null : _addExercise,
                      onNotes: _writeWorkoutNotes,
                      onSettings: _openWorkoutSettings,
                    ),
                ],
              ),
              if (_restOverlayOpen)
                Positioned.fill(
                  child: _RestTimerOverlay(
                    remainingSeconds: _restRemainingSeconds,
                    totalSeconds: _restTotalSeconds,
                    onAddTen: () => _adjustRest(10),
                    onSubtractTen: () => _adjustRest(-10),
                    onFinish: () {
                      _stopRestTimer();
                      setState(() => _restOverlayOpen = false);
                    },
                    onClose: () => setState(() => _restOverlayOpen = false),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return Theme(data: AppTheme.light, child: scaffold);
  }

  void _toggleTrainingTimer() {
    final now = DateTime.now();
    _save(
      _workout!.timerRunningSince == null
          ? _workout!.startTimer(now)
          : _workout!.pauseTimer(now),
    );
  }

  void _finishTitleEditing() {
    _save(_workout!);
    if (mounted) setState(() => _editingTitle = false);
  }

  /// Saves the training and returns to the previous screen.
  ///
  /// Used by the header back action, including blank trainings created from a
  /// rest day in the journal.
  void _leaveWorkout() {
    FocusManager.instance.primaryFocus?.unfocus();
    _save(_workout!);
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else if (mounted) {
      GoRouter.maybeOf(context)?.go('/');
    }
  }

  void _minimize() {
    FocusManager.instance.primaryFocus?.unfocus();
    _save(_workout!);
    // The workout may sit above plain Navigator routes (journal day detail),
    // where a direct go('/') would leave an empty navigation stack.
    Navigator.of(context).popUntil((route) => route.isFirst);
    if (!mounted) return;
    GoRouter.maybeOf(context)?.go('/');
  }

  void _updateExercise(int exerciseIndex, PerformedExercise exercise) {
    final exercises = [..._workout!.exercises];
    exercises[exerciseIndex] = exercise;
    _save(_workout!.copyWith(exercises: exercises));
  }

  Future<void> _writeWorkoutNotes() async {
    final controller = TextEditingController(text: _workout!.comment ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('训练心得'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 4,
          maxLines: 8,
          decoration: const InputDecoration(hintText: '记录今天训练的感觉'),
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
    if (value != null) {
      _save(_workout!.copyWith(comment: value));
    }
  }

  Future<void> _openWorkoutSettings() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                '训练设置',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.notes),
              title: const Text('记录训练心得'),
              onTap: () => Navigator.pop(context, 'notes'),
            ),
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('手动开始组间休息'),
              onTap: () => Navigator.pop(context, 'rest'),
            ),
            ListTile(
              leading: const Icon(
                Icons.flag_outlined,
                color: AppColors.collarRed,
              ),
              title: const Text('结束训练'),
              onTap: () => Navigator.pop(context, 'finish'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'notes') {
      await _writeWorkoutNotes();
    } else if (action == 'rest') {
      final exercise = _workout!.exercises.isEmpty
          ? null
          : _workout!.exercises.first;
      _startRestTimer(exercise?.restSeconds ?? 180);
    } else if (action == 'finish') {
      await _requestEnd();
    }
  }

  Future<void> _openExerciseMenu(int exerciseIndex) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final exercise = _workout!.exercises[exerciseIndex];
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                exercise.name,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('设置组间休息'),
              subtitle: Text('${exercise.restSeconds}秒'),
              onTap: () => Navigator.pop(context, 'rest-config'),
            ),
            ListTile(
              leading: const Icon(Icons.swap_horiz),
              title: const Text('替换动作'),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            if (exerciseIndex > 0)
              ListTile(
                leading: const Icon(Icons.arrow_upward),
                title: const Text('上移动作'),
                onTap: () => Navigator.pop(context, 'up'),
              ),
            if (exerciseIndex < _workout!.exercises.length - 1)
              ListTile(
                leading: const Icon(Icons.arrow_downward),
                title: const Text('下移动作'),
                onTap: () => Navigator.pop(context, 'down'),
              ),
            ListTile(
              leading: const Icon(Icons.skip_next),
              title: const Text('跳过整个动作'),
              onTap: () => Navigator.pop(context, 'skip'),
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline,
                color: AppColors.collarRed,
              ),
              title: const Text('删除动作'),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'rest-config':
        await _configureRestSeconds(exerciseIndex);
      case 'rename':
        await _replaceExerciseName(exerciseIndex);
      case 'up':
        _moveExercise(exerciseIndex, exerciseIndex - 1);
      case 'down':
        _moveExercise(exerciseIndex, exerciseIndex + 1);
      case 'skip':
        _skipExercise(exerciseIndex);
      case 'delete':
        await _deleteExercise(exerciseIndex);
    }
  }

  Future<void> _configureRestSeconds(int exerciseIndex) async {
    final exercise = _workout!.exercises[exerciseIndex];
    final value = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('组间休息时间'),
        children: [
          for (final seconds in [60, 90, 120, 180, 240, 300])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, seconds),
              child: Text(
                '$seconds 秒${seconds == exercise.restSeconds ? '（当前）' : ''}',
              ),
            ),
        ],
      ),
    );
    if (value != null) {
      _updateExercise(exerciseIndex, exercise.copyWith(restSeconds: value));
    }
  }

  Future<void> _replaceExerciseName(int exerciseIndex) async {
    final exercise = _workout!.exercises[exerciseIndex];
    final controller = TextEditingController(text: exercise.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('替换动作'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: '动作名称'),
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
    if (name != null && name.isNotEmpty) {
      _updateExercise(exerciseIndex, exercise.copyWith(name: name));
    }
  }

  void _moveExercise(int from, int to) {
    if (to < 0 || to >= _workout!.exercises.length) return;
    final exercises = [..._workout!.exercises];
    final item = exercises.removeAt(from);
    exercises.insert(to, item);
    _save(_workout!.copyWith(exercises: exercises));
  }

  Future<void> _deleteExercise(int exerciseIndex) async {
    final exercise = _workout!.exercises[exerciseIndex];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除动作？'),
        content: Text('“${exercise.name}”及本次录入的组数据将从当前训练中删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final exercises = [..._workout!.exercises]..removeAt(exerciseIndex);
    _save(_workout!.copyWith(exercises: exercises));
  }

  Future<void> _openSetMenu(int exerciseIndex, int setIndex) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final set = _workout!.exercises[exerciseIndex].sets[setIndex];
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                '第${setIndex + 1}组',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (set.status == SetStatus.pending) ...[
              ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: const Text('手动开始休息计时'),
                onTap: () => Navigator.pop(context, 'rest'),
              ),
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('复制本组'),
                onTap: () => Navigator.pop(context, 'copy'),
              ),
              ListTile(
                leading: const Icon(Icons.skip_next),
                title: const Text('跳过本组'),
                onTap: () => Navigator.pop(context, 'skip'),
              ),
            ] else
              ListTile(
                leading: const Icon(Icons.undo),
                title: const Text('取消完成/跳过'),
                onTap: () => Navigator.pop(context, 'reset'),
              ),
            ListTile(
              leading: const Icon(Icons.notes),
              title: const Text('输入组备注'),
              subtitle: set.note.isEmpty ? null : Text(set.note),
              onTap: () => Navigator.pop(context, 'note'),
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline,
                color: AppColors.collarRed,
              ),
              title: const Text('删除'),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'rest':
        final exercise = _workout!.exercises[exerciseIndex];
        _startRestTimer(exercise.restSeconds);
      case 'copy':
        _copySet(exerciseIndex, setIndex);
      case 'skip':
        _skipSet(exerciseIndex, setIndex);
      case 'reset':
        _resetSet(exerciseIndex, setIndex);
      case 'note':
        await _editSetNote(exerciseIndex, setIndex);
      case 'delete':
        _deleteSet(exerciseIndex, setIndex);
    }
  }

  void _copySet(int exerciseIndex, int setIndex) {
    final exercises = [..._workout!.exercises];
    final exercise = exercises[exerciseIndex];
    final source = exercise.sets[setIndex];
    exercises[exerciseIndex] = exercise.copyWith(
      sets: [
        ...exercise.sets,
        PerformedSet(
          planned: source.planned,
          actualWeightKg: source.actualWeightKg,
          actualReps: source.actualReps,
          actualRpe: source.actualRpe,
          note: source.note,
          wasAdded: true,
        ),
      ],
    );
    _save(_workout!.copyWith(exercises: exercises));
  }

  void _deleteSet(int exerciseIndex, int setIndex) {
    final exercises = [..._workout!.exercises];
    final exercise = exercises[exerciseIndex];
    final sets = [...exercise.sets]..removeAt(setIndex);
    exercises[exerciseIndex] = exercise.copyWith(sets: sets);
    _save(_workout!.copyWith(exercises: exercises));
  }

  Future<void> _editSetNote(int exerciseIndex, int setIndex) async {
    final exercise = _workout!.exercises[exerciseIndex];
    final controller = TextEditingController(
      text: exercise.sets[setIndex].note,
    );
    final note = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('组备注'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(hintText: '例如：动作节奏、疼痛或调整'),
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
    if (note != null) {
      _updateSet(
        exerciseIndex,
        setIndex,
        exercise.sets[setIndex].copyWith(note: note),
      );
    }
  }

  void _showExerciseHistory(PerformedExercise exercise) {
    final history = ref
        .read(workoutRepositoryProvider)
        .list()
        .where(
          (workout) =>
              workout.status == WorkoutStatus.completed &&
              workout.exercises.any((item) => item.name == exercise.name),
        )
        .take(8)
        .toList();
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${exercise.name}历史',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (history.isEmpty)
              const ListTile(title: Text('还没有完成记录'))
            else
              for (final workout in history)
                ListTile(
                  title: Text(
                    '${workout.date.year}/${workout.date.month}/${workout.date.day}',
                  ),
                  subtitle: Text(
                    workout.exercises
                        .where((item) => item.name == exercise.name)
                        .expand((item) => item.sets)
                        .where((set) => set.status == SetStatus.completed)
                        .map(
                          (set) =>
                              '${_format(set.actualWeightKg ?? set.planned.weightKg)}kg×${set.actualReps ?? set.planned.reps}',
                        )
                        .join(' · '),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  PerformedSet? get _activeSet {
    final target = _target;
    final workout = _workout;
    if (target == null || workout == null) return null;
    if (target.exerciseIndex >= workout.exercises.length) return null;
    final sets = workout.exercises[target.exerciseIndex].sets;
    if (target.setIndex >= sets.length) return null;
    return sets[target.setIndex];
  }

  WeightUnit get _unit => ref.read(weightUnitProvider);

  double? _valueForTarget(_SetTarget target) {
    final workout = _workout;
    if (workout == null) return null;
    final set = workout.exercises[target.exerciseIndex].sets[target.setIndex];
    if (target.dropId != null) {
      for (final drop in set.dropSets) {
        if (drop.id != target.dropId) continue;
        return target.field == _SetField.weight
            ? drop.weightKg
            : drop.reps?.toDouble();
      }
      return null;
    }
    if (target.field == _SetField.weight) {
      return set.actualWeightKg ?? set.planned.weightKg;
    }
    return (set.actualReps ?? set.planned.reps).toDouble();
  }

  void _selectValue(
    int exerciseIndex,
    int setIndex,
    _SetField field, {
    String? dropId,
  }) {
    if (_target != null) _commitBuffer();
    final target = _SetTarget(
      exerciseIndex: exerciseIndex,
      setIndex: setIndex,
      field: field,
      dropId: dropId,
    );
    final value = _valueForTarget(target);
    setState(() {
      _target = target;
      _editBuffer = value == null
          ? ''
          : (field == _SetField.weight
                ? formatWeightValue(value, _unit)
                : value.round().toString());
      _bufferFresh = true;
      _keypadVisible = true;
    });
  }

  void _appendDigit(String digit) {
    if (_target == null) return;
    setState(() {
      if (_bufferFresh) {
        _editBuffer = digit;
        _bufferFresh = false;
      } else {
        _editBuffer = _editBuffer == '0' ? digit : '$_editBuffer$digit';
      }
      _applyBuffer();
    });
  }

  void _appendDecimal() {
    if (_target == null || _editBuffer.contains('.')) return;
    setState(() {
      _editBuffer = _bufferFresh || _editBuffer.isEmpty
          ? '0.'
          : '$_editBuffer.';
      _bufferFresh = false;
    });
  }

  void _backspace() {
    if (_target == null) return;
    setState(() {
      if (_bufferFresh) {
        _editBuffer = '';
        _bufferFresh = false;
      } else if (_editBuffer.isNotEmpty) {
        _editBuffer = _editBuffer.substring(0, _editBuffer.length - 1);
      }
      _applyBuffer();
    });
  }

  void _applyBuffer() {
    final target = _target;
    if (target == null) return;
    final typed = double.tryParse(_editBuffer);
    if (typed == null) return;
    if (target.field == _SetField.reps) {
      final reps = typed.round();
      if (reps <= 0) return;
      _writeSetValue(target, reps: reps);
      return;
    }
    _writeSetValue(target, weightKg: typedWeightToKilograms(typed, _unit));
  }

  void _writeSetValue(_SetTarget target, {double? weightKg, int? reps}) {
    final workout = _workout;
    if (workout == null) return;
    final exercise = workout.exercises[target.exerciseIndex];
    final set = exercise.sets[target.setIndex];
    PerformedSet updated;
    if (target.dropId != null) {
      final drops = [
        for (final drop in set.dropSets)
          if (drop.id == target.dropId)
            drop.copyWith(weightKg: weightKg, reps: reps)
          else
            drop,
      ];
      updated = set.copyWith(dropSets: drops);
    } else if (target.field == _SetField.weight) {
      updated = set.copyWith(actualWeightKg: weightKg);
    } else {
      updated = set.copyWith(actualReps: reps);
    }
    _updateSet(target.exerciseIndex, target.setIndex, updated);
  }

  Future<void> _closeKeypad() async {
    _commitBuffer();
    if (!mounted) return;
    setState(() {
      _target = null;
      _editBuffer = '';
      _bufferFresh = false;
      _keypadVisible = false;
    });
  }

  void _commitBuffer() {
    final target = _target;
    if (target == null || _editBuffer.isEmpty) return;
    _applyBuffer();
  }

  Future<void> _chooseRpe(int exerciseIndex, int setIndex) async {
    final current = _workout!.exercises[exerciseIndex].sets[setIndex];
    final rpe = await showRpeSheet(
      context,
      current.actualRpe ?? current.planned.rpe,
    );
    if (rpe == null || !mounted) return;
    _updateSet(
      exerciseIndex,
      setIndex,
      _workout!.exercises[exerciseIndex].sets[setIndex].copyWith(
        actualRpe: rpe,
      ),
    );
  }

  void _toggleWarmup() {
    final target = _target;
    if (target == null) return;
    final set = _activeSet;
    if (set == null) return;
    _updateSet(
      target.exerciseIndex,
      target.setIndex,
      set.copyWith(isWarmup: !set.isWarmup),
    );
    setState(() {});
  }

  void _addDropSet() {
    final target = _target;
    final set = _activeSet;
    if (target == null || set == null) return;
    final parent = set.dropSets.isEmpty
        ? PerformedDropSet(
            id: const Uuid().v4(),
            weightKg: set.actualWeightKg ?? set.planned.weightKg,
            reps: set.actualReps ?? set.planned.reps,
          )
        : set.dropSets.last;
    final next = PerformedDropSet(
      id: const Uuid().v4(),
      weightKg: parent.weightKg,
      reps: parent.reps,
    );
    _updateSet(
      target.exerciseIndex,
      target.setIndex,
      set.copyWith(dropSets: [...set.dropSets, next]),
    );
  }

  void _toggleDropDone(int exerciseIndex, int setIndex, String dropId) {
    final set = _workout!.exercises[exerciseIndex].sets[setIndex];
    _updateSet(
      exerciseIndex,
      setIndex,
      set.copyWith(
        dropSets: [
          for (final drop in set.dropSets)
            if (drop.id == dropId) drop.copyWith(done: !drop.done) else drop,
        ],
      ),
    );
  }

  void _deleteDropSet(int exerciseIndex, int setIndex, String dropId) {
    final set = _workout!.exercises[exerciseIndex].sets[setIndex];
    _updateSet(
      exerciseIndex,
      setIndex,
      set.copyWith(
        dropSets: [
          for (final drop in set.dropSets)
            if (drop.id != dropId) drop,
        ],
      ),
    );
  }

  void _duplicateSetBelow(int exerciseIndex, int setIndex) {
    final exercises = [..._workout!.exercises];
    final exercise = exercises[exerciseIndex];
    final source = exercise.sets[setIndex];
    final copy = PerformedSet(
      planned: source.planned,
      actualWeightKg: source.actualWeightKg,
      actualReps: source.actualReps,
      actualRpe: source.actualRpe,
      wasAdded: true,
      note: source.note,
      isWarmup: source.isWarmup,
      dropSets: [
        for (final drop in source.dropSets)
          PerformedDropSet(
            id: const Uuid().v4(),
            weightKg: drop.weightKg,
            reps: drop.reps,
          ),
      ],
    );
    final sets = [...exercise.sets]..insert(setIndex + 1, copy);
    exercises[exerciseIndex] = exercise.copyWith(sets: sets);
    _save(_workout!.copyWith(exercises: exercises));
    setState(() {
      _target = _SetTarget(
        exerciseIndex: exerciseIndex,
        setIndex: setIndex + 1,
        field: _target?.field ?? _SetField.weight,
      );
      _editBuffer = '';
    });
  }

  void _copyToNeighbour(int exerciseIndex, int setIndex, int offset) {
    final exercise = _workout!.exercises[exerciseIndex];
    final targetIndex = setIndex + offset;
    if (targetIndex < 0 || targetIndex >= exercise.sets.length) return;
    final source = exercise.sets[setIndex];
    final neighbour = exercise.sets[targetIndex];
    final sets = [...exercise.sets];
    sets[targetIndex] = neighbour.copyWith(
      actualWeightKg: source.actualWeightKg ?? source.planned.weightKg,
      actualReps: source.actualReps ?? source.planned.reps,
      actualRpe: source.actualRpe ?? source.planned.rpe,
      isWarmup: source.isWarmup,
    );
    _updateExercise(exerciseIndex, exercise.copyWith(sets: sets));
  }

  void _handleKeypadAction(WorkoutKeypadAction action) {
    final target = _target;
    switch (action) {
      case WorkoutKeypadAction.unit:
        if (target != null) _commitBuffer();
        ref.read(weightUnitProvider.notifier).toggle();
        setState(() {
          if (target != null) {
            final value = _valueForTarget(target);
            _editBuffer = value == null
                ? ''
                : (target.field == _SetField.weight
                      ? formatWeightValue(value, _unit)
                      : value.round().toString());
            _bufferFresh = true;
          }
        });
        break;
      case WorkoutKeypadAction.warmup:
        _toggleWarmup();
        break;
      case WorkoutKeypadAction.dropSet:
        _addDropSet();
        break;
      case WorkoutKeypadAction.addSet:
        if (target != null) {
          _duplicateSetBelow(target.exerciseIndex, target.setIndex);
        }
        break;
      case WorkoutKeypadAction.copyUp:
        if (target != null) {
          _copyToNeighbour(target.exerciseIndex, target.setIndex, -1);
        }
        break;
      case WorkoutKeypadAction.copyDown:
        if (target != null) {
          _copyToNeighbour(target.exerciseIndex, target.setIndex, 1);
        }
        break;
      case WorkoutKeypadAction.rpe:
        if (target != null) {
          _chooseRpe(target.exerciseIndex, target.setIndex);
        }
        break;
    }
  }

  void _dragRestBubble(DragUpdateDetails details, Size area) {
    final current =
        _restBubbleOffset ?? Offset(area.width - 88, area.height - 96);
    final next = current + details.delta;
    setState(() {
      _restBubbleOffset = Offset(
        next.dx.clamp(0.0, area.width - 70),
        next.dy.clamp(0.0, area.height - 70),
      );
    });
  }

  void _openRestOverlay() {
    if (_restRemainingSeconds <= 0) return;
    setState(() => _restOverlayOpen = true);
  }

  void _adjustRest(int seconds) {
    final next = (_restRemainingSeconds + seconds).clamp(0, 3599);
    setState(() {
      _restRemainingSeconds = next;
      if (next == 0) _restTimer?.cancel();
    });
  }

  void _startRestTimer(int seconds) {
    _restTimer?.cancel();
    setState(() {
      _restTotalSeconds = seconds;
      _restRemainingSeconds = seconds;
    });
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

  Widget _buildOverview() {
    final workingSets = _workout!.exercises
        .expand((exercise) => exercise.sets)
        .where((set) => set.isWorking)
        .toList();
    final completed = workingSets
        .where((set) => set.status == SetStatus.completed)
        .length;
    final total = workingSets.length;
    final unit = ref.watch(weightUnitProvider);
    return LayoutBuilder(
      builder: (context, constraints) {
        final area = Size(constraints.maxWidth, constraints.maxHeight);
        final bubbleOffset =
            _restBubbleOffset ?? Offset(area.width - 88, area.height - 96);
        return Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
              children: [
                Row(
                  children: [
                    Text(
                      '已完成 $completed / $total 组',
                      style: const TextStyle(
                        color: _WorkoutColors.muted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (_session?.isDeload ?? false)
                      const Chip(label: Text('减载周')),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: total == 0 ? 0 : completed / total,
                    minHeight: 7,
                    color: _WorkoutColors.accent,
                    backgroundColor: _WorkoutColors.line,
                  ),
                ),
                const SizedBox(height: 18),
                if (_workout!.exercises.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        '今天还没有动作，点击底部“加动作”开始。',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else
                  for (
                    var index = 0;
                    index < _workout!.exercises.length;
                    index++
                  )
                    _ExerciseOverviewCard(
                      exerciseIndex: index,
                      exercise: _workout!.exercises[index],
                      expanded: _expandedExerciseIds.contains(
                        _workout!.exercises[index].id,
                      ),
                      unit: unit,
                      activeTarget: _target,
                      editBuffer: _editBuffer,
                      onOpen: () {
                        final id = _workout!.exercises[index].id;
                        setState(() {
                          if (!_expandedExerciseIds.add(id)) {
                            _expandedExerciseIds.remove(id);
                          }
                        });
                      },
                      onSettings: () => _openExerciseMenu(index),
                      onNotesChanged: (value) => _updateExercise(
                        index,
                        _workout!.exercises[index].copyWith(notes: value),
                      ),
                      onSetToggle: (setIndex) {
                        final current =
                            _workout!.exercises[index].sets[setIndex];
                        if (current.status == SetStatus.pending) {
                          _completeSet(index, setIndex);
                        } else {
                          _resetSet(index, setIndex);
                        }
                      },
                      onSetMenu: (setIndex) => _openSetMenu(index, setIndex),
                      onSelectValue: (setIndex, field, {dropId}) =>
                          _selectValue(index, setIndex, field, dropId: dropId),
                      onSetRpe: (setIndex) => _chooseRpe(index, setIndex),
                      onDropToggle: (setIndex, dropId) =>
                          _toggleDropDone(index, setIndex, dropId),
                      onDropDelete: (setIndex, dropId) =>
                          _deleteDropSet(index, setIndex, dropId),
                      onAddSet: () => _addSet(index),
                      onHistory: () =>
                          _showExerciseHistory(_workout!.exercises[index]),
                    ),
              ],
            ),
            Positioned(
              left: bubbleOffset.dx,
              top: bubbleOffset.dy,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                switchInCurve: Curves.easeOutBack,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(scale: animation, child: child),
                  );
                },
                child: _restRemainingSeconds > 0
                    ? GestureDetector(
                        onPanUpdate: (details) =>
                            _dragRestBubble(details, area),
                        child: _RestTimerBubble(
                          key: const ValueKey('rest-timer'),
                          remainingSeconds: _restRemainingSeconds,
                          totalSeconds: _restTotalSeconds,
                          onTap: _openRestOverlay,
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('no-rest-timer')),
              ),
            ),
          ],
        );
      },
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
    _save(_workout!.startTimer(DateTime.now()));
    _startRestTimer(exercise.restSeconds);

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
    FocusManager.instance.primaryFocus?.unfocus();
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
    final enteredTitle = _titleController.text.trim();
    final updated = enteredTitle.isEmpty
        ? workout.copyWith(title: '力量举训练')
        : workout.copyWith(title: enteredTitle);
    setState(() => _workout = updated);
    ref.read(workoutRepositoryProvider).save(updated);
    final sessionId = widget.sessionId;
    if (sessionId != null) {
      ref.invalidate(workoutBySessionProvider(sessionId));
    }
    ref.invalidate(workoutLogsProvider);
    ref.invalidate(workoutByIdProvider(updated.id));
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
    FocusManager.instance.primaryFocus?.unfocus();
    final pending = _workout!.exercises
        .expand((exercise) => exercise.sets)
        .where((set) => set.status == SetStatus.pending)
        .length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('完成训练？'),
        content: Text(
          pending > 0
              ? '还有 $pending 个组未完成，完成后这些组会保留为未完成状态。'
              : '完成后会记录本次训练的感受，并结束本次训练。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('完成训练'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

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

    final finished = _workout!.pauseTimer(DateTime.now());
    _restTimer?.cancel();
    _save(
      finished.copyWith(
        status: WorkoutStatus.completed,
        completedAt: DateTime.now().toUtc(),
        feeling: feeling,
        comment: comment,
      ),
    );
    final sessionId = widget.sessionId;
    if (sessionId != null) {
      ref.invalidate(workoutBySessionProvider(sessionId));
    }
    if (mounted) Navigator.of(context).pop();
  }

  String _format(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';

  String _formatElapsed(Duration duration) {
    final safe = duration.isNegative ? Duration.zero : duration;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(safe.inHours)}:${two(safe.inMinutes.remainder(60))}:'
        '${two(safe.inSeconds.remainder(60))}';
  }
}

abstract final class _WorkoutColors {
  static const accent = AppColors.plateBlue;
  static const blue = accent;
  static const success = AppColors.plateGreen;
  static const rest = AppColors.loadingYellow;
  static const background = AppColors.paper;
  static const muted = AppColors.steel;
  static const line = AppColors.surfaceMuted;
}

class _WorkoutHeader extends StatelessWidget {
  const _WorkoutHeader({
    required this.elapsed,
    required this.timerRunning,
    required this.editingTitle,
    required this.titleController,
    required this.canFinish,
    required this.onToggleTimer,
    required this.onEditTitle,
    required this.onFinishTitle,
    required this.onTitleSubmitted,
    required this.onBack,
  });

  final String elapsed;
  final bool timerRunning;
  final bool editingTitle;
  final TextEditingController titleController;
  final bool canFinish;
  final VoidCallback onToggleTimer;
  final VoidCallback onEditTitle;
  final VoidCallback onFinishTitle;
  final ValueChanged<String> onTitleSubmitted;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 16, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    elapsed,
                    style: AppType.dataHero.copyWith(
                      color: _WorkoutColors.blue,
                      fontSize: 38,
                    ),
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: timerRunning ? '暂停计时' : '开始/继续计时',
                onPressed: onToggleTimer,
                icon: Icon(
                  timerRunning ? Icons.pause : Icons.play_arrow,
                  color: _WorkoutColors.accent,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _WorkoutColors.blue,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(84, 46),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                ),
                onPressed: onBack,
                child: Text(canFinish ? '完成' : '返回'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (editingTitle)
            TextField(
              controller: titleController,
              autofocus: true,
              textInputAction: TextInputAction.done,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                hintText: '输入训练标题',
                filled: false,
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                suffixIcon: IconButton(
                  onPressed: onFinishTitle,
                  icon: const Icon(Icons.check),
                ),
              ),
              onSubmitted: onTitleSubmitted,
            )
          else
            Row(
              children: [
                Expanded(
                  child: Text(
                    titleController.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '修改训练标题',
                  onPressed: onEditTitle,
                  icon: const Icon(Icons.edit_outlined),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _WorkoutBottomBar extends StatelessWidget {
  const _WorkoutBottomBar({
    required this.onMinimize,
    required this.onAddExercise,
    required this.onNotes,
    required this.onSettings,
  });

  final VoidCallback onMinimize;
  final VoidCallback? onAddExercise;
  final VoidCallback onNotes;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: _WorkoutColors.line)),
        ),
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Row(
          children: [
            Expanded(
              child: _WorkoutBarAction(
                icon: Icons.close_fullscreen,
                label: '最小化',
                onTap: onMinimize,
              ),
            ),
            Expanded(
              child: _WorkoutBarAction(
                icon: Icons.add_circle,
                label: '加动作',
                emphasis: true,
                onTap: onAddExercise,
              ),
            ),
            Expanded(
              child: _WorkoutBarAction(
                icon: Icons.edit_note,
                label: '写心得',
                onTap: onNotes,
              ),
            ),
            Expanded(
              child: _WorkoutBarAction(
                icon: Icons.grid_view,
                label: '设置',
                onTap: onSettings,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkoutBarAction extends StatelessWidget {
  const _WorkoutBarAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.emphasis = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: emphasis ? 30 : 25,
              color: emphasis ? _WorkoutColors.blue : _WorkoutColors.muted,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: emphasis ? _WorkoutColors.blue : _WorkoutColors.muted,
                fontWeight: emphasis ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExerciseGlyph extends StatelessWidget {
  const _ExerciseGlyph({required this.type});

  final LiftType type;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 70,
      height: 62,
      decoration: BoxDecoration(
        color: _WorkoutColors.blue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(
        switch (type) {
          LiftType.squat => Icons.accessibility_new,
          LiftType.bench => Icons.airline_seat_flat,
          LiftType.deadlift => Icons.fitness_center,
          LiftType.accessory => Icons.sports_gymnastics,
        },
        size: 36,
        color: _WorkoutColors.blue,
      ),
    );
  }
}

class _RestTimerBubble extends StatelessWidget {
  const _RestTimerBubble({
    super.key,
    required this.remainingSeconds,
    required this.totalSeconds,
    required this.onTap,
  });

  final int remainingSeconds;
  final int totalSeconds;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final active = remainingSeconds > 0;
    final progress = active && totalSeconds > 0
        ? remainingSeconds / totalSeconds
        : 0.0;
    return Material(
      key: const ValueKey('rest-timer-surface'),
      color: AppColors.surface,
      elevation: 8,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 70,
          height: 70,
          child: Stack(
            alignment: Alignment.center,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(end: progress),
                duration: const Duration(milliseconds: 350),
                builder: (context, value, child) {
                  return SizedBox(
                    width: 70,
                    height: 70,
                    child: CircularProgressIndicator(
                      value: value,
                      strokeWidth: 6,
                      strokeCap: StrokeCap.round,
                      color: _WorkoutColors.rest,
                      backgroundColor: _WorkoutColors.line,
                    ),
                  );
                },
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '组间休息',
                    style: TextStyle(
                      color: _WorkoutColors.muted,
                      fontSize: 8,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    active
                        ? '${(remainingSeconds ~/ 60).toString().padLeft(2, '0')}:'
                              '${(remainingSeconds % 60).toString().padLeft(2, '0')}'
                        : '00:00',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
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
}

/// Exercise note that stays read-only until the pencil is tapped, so the
/// phone keyboard cannot pop up while a set value is being typed.
class _ExerciseNotes extends StatefulWidget {
  const _ExerciseNotes({required this.notes, required this.onChanged});

  final String notes;
  final ValueChanged<String> onChanged;

  @override
  State<_ExerciseNotes> createState() => _ExerciseNotesState();
}

class _ExerciseNotesState extends State<_ExerciseNotes> {
  late final TextEditingController _controller;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.notes);
  }

  @override
  void didUpdateWidget(covariant _ExerciseNotes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.notes != widget.notes) {
      _controller.text = widget.notes;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _stopEditing() {
    if (!_editing) return;
    FocusScope.of(context).unfocus();
    setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_editing) {
      return TextFormField(
        key: const ValueKey('exercise-notes-field'),
        controller: _controller,
        autofocus: true,
        maxLines: 3,
        minLines: 1,
        decoration: InputDecoration(
          hintText: '输入动作备注',
          prefixIcon: const Icon(Icons.edit_outlined),
          suffixIcon: IconButton(
            key: const ValueKey('exercise-notes-done'),
            tooltip: '完成备注',
            onPressed: _stopEditing,
            icon: const Icon(Icons.check),
          ),
        ),
        onChanged: widget.onChanged,
        onTapOutside: (_) => _stopEditing(),
      );
    }
    final hasNote = widget.notes.trim().isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const ValueKey('exercise-notes-summary'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _editing = true),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  hasNote ? widget.notes : '点击输入动作备注',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: hasNote ? AppColors.carbon : _WorkoutColors.muted,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                key: const ValueKey('exercise-notes-edit'),
                tooltip: '编辑动作备注',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _editing = true),
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: _WorkoutColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExerciseOverviewCard extends StatelessWidget {
  const _ExerciseOverviewCard({
    required this.exerciseIndex,
    required this.exercise,
    required this.expanded,
    required this.unit,
    required this.activeTarget,
    required this.editBuffer,
    required this.onOpen,
    required this.onSettings,
    required this.onNotesChanged,
    required this.onSetToggle,
    required this.onSetMenu,
    required this.onSelectValue,
    required this.onSetRpe,
    required this.onDropToggle,
    required this.onDropDelete,
    required this.onAddSet,
    required this.onHistory,
  });

  final int exerciseIndex;
  final PerformedExercise exercise;
  final bool expanded;
  final WeightUnit unit;
  final _SetTarget? activeTarget;
  final String editBuffer;
  final VoidCallback onOpen;
  final VoidCallback onSettings;
  final ValueChanged<String> onNotesChanged;
  final ValueChanged<int> onSetToggle;
  final ValueChanged<int> onSetMenu;
  final void Function(int setIndex, _SetField field, {String? dropId})
  onSelectValue;
  final ValueChanged<int> onSetRpe;
  final void Function(int setIndex, String dropId) onDropToggle;
  final void Function(int setIndex, String dropId) onDropDelete;
  final VoidCallback onAddSet;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final working = exercise.sets.where((set) => set.isWorking).toList();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 10, 16),
              child: Row(
                children: [
                  _ExerciseGlyph(type: exercise.type),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                exercise.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (!exercise.planned)
                              const Text(
                                '额外',
                                style: TextStyle(
                                  color: _WorkoutColors.muted,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${working.where((set) => set.status == SetStatus.completed).length}'
                          ' / ${working.length} 组',
                          style: const TextStyle(color: _WorkoutColors.muted),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 5,
                          children: [
                            for (final set in working)
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: set.status == SetStatus.completed
                                      ? _WorkoutColors.accent
                                      : _WorkoutColors.line,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '动作设置',
                    onPressed: onSettings,
                    icon: const Icon(
                      Icons.settings,
                      color: _WorkoutColors.accent,
                      size: 28,
                    ),
                  ),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: const Icon(
                      Icons.keyboard_arrow_down,
                      color: _WorkoutColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            child: expanded
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      children: [
                        const Divider(height: 1),
                        const SizedBox(height: 12),
                        _ExerciseNotes(
                          notes: exercise.notes,
                          onChanged: onNotesChanged,
                        ),
                        const SizedBox(height: 12),
                        for (
                          var setIndex = 0;
                          setIndex < exercise.sets.length;
                          setIndex++
                        )
                          _WorkoutSetRow(
                            exerciseIndex: exerciseIndex,
                            setIndex: setIndex,
                            set: exercise.sets[setIndex],
                            unit: unit,
                            activeTarget: activeTarget,
                            editBuffer: editBuffer,
                            onSelectWeight: () =>
                                onSelectValue(setIndex, _SetField.weight),
                            onSelectReps: () =>
                                onSelectValue(setIndex, _SetField.reps),
                            onToggle: () => onSetToggle(setIndex),
                            onMenu: () => onSetMenu(setIndex),
                            onRpe: () => onSetRpe(setIndex),
                            onDropWeight: (dropId) => onSelectValue(
                              setIndex,
                              _SetField.weight,
                              dropId: dropId,
                            ),
                            onDropReps: (dropId) => onSelectValue(
                              setIndex,
                              _SetField.reps,
                              dropId: dropId,
                            ),
                            onDropToggle: (dropId) =>
                                onDropToggle(setIndex, dropId),
                            onDropDelete: (dropId) =>
                                onDropDelete(setIndex, dropId),
                          ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: onAddSet,
                                child: const Text('新增一组'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: onHistory,
                                child: const Text('动作历史'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

enum _SetField { weight, reps }

class _SetTarget {
  const _SetTarget({
    required this.exerciseIndex,
    required this.setIndex,
    required this.field,
    this.dropId,
  });

  final int exerciseIndex;
  final int setIndex;
  final _SetField field;
  final String? dropId;

  bool matches(
    int exerciseIndex,
    int setIndex,
    _SetField field,
    String? dropId,
  ) {
    return this.exerciseIndex == exerciseIndex &&
        this.setIndex == setIndex &&
        this.field == field &&
        this.dropId == dropId;
  }
}

class _WorkoutSetRow extends StatelessWidget {
  const _WorkoutSetRow({
    required this.exerciseIndex,
    required this.setIndex,
    required this.set,
    required this.unit,
    required this.activeTarget,
    required this.editBuffer,
    required this.onSelectWeight,
    required this.onSelectReps,
    required this.onToggle,
    required this.onMenu,
    required this.onRpe,
    required this.onDropWeight,
    required this.onDropReps,
    required this.onDropToggle,
    required this.onDropDelete,
  });

  final int exerciseIndex;
  final int setIndex;
  final PerformedSet set;
  final WeightUnit unit;
  final _SetTarget? activeTarget;
  final String editBuffer;
  final VoidCallback onSelectWeight;
  final VoidCallback onSelectReps;
  final VoidCallback onToggle;
  final VoidCallback onMenu;
  final VoidCallback onRpe;
  final ValueChanged<String> onDropWeight;
  final ValueChanged<String> onDropReps;
  final ValueChanged<String> onDropToggle;
  final ValueChanged<String> onDropDelete;

  @override
  Widget build(BuildContext context) {
    final done = set.status == SetStatus.completed;
    final skipped = set.status == SetStatus.skipped;
    final muted = done ? Colors.white70 : _WorkoutColors.muted;
    final weight = set.actualWeightKg ?? set.planned.weightKg;
    final reps = set.actualReps ?? set.planned.reps;
    final rpe = set.actualRpe ?? set.planned.rpe;
    final activeWeight =
        activeTarget?.matches(
          exerciseIndex,
          setIndex,
          _SetField.weight,
          null,
        ) ??
        false;
    final activeReps =
        activeTarget?.matches(exerciseIndex, setIndex, _SetField.reps, null) ??
        false;
    return Opacity(
      opacity: skipped ? 0.72 : 1,
      child: Container(
        key: ValueKey('workout-set-row-$setIndex'),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(8, 9, 6, 9),
        decoration: BoxDecoration(
          color: done ? _WorkoutColors.success : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: done ? _WorkoutColors.success : _WorkoutColors.line,
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 62,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: done
                        ? Colors.white.withValues(alpha: 0.18)
                        : set.isWarmup
                        ? AppColors.loadingYellow.withValues(alpha: 0.18)
                        : Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    set.isWarmup ? '热' : '${setIndex + 1}',
                    style: AppType.data.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: done
                          ? Colors.white
                          : set.isWarmup
                          ? AppColors.carbon
                          : AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _MetricValueCell(
                    fieldKey: ValueKey('weight-field-$setIndex'),
                    valueKey: ValueKey('weight-value-$setIndex'),
                    label: unit.label,
                    text: activeWeight && editBuffer.isNotEmpty
                        ? editBuffer
                        : formatWeightValue(weight, unit),
                    accented: done,
                    active: activeWeight,
                    onTap: onSelectWeight,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _MetricValueCell(
                    fieldKey: ValueKey('reps-field-$setIndex'),
                    valueKey: ValueKey('reps-value-$setIndex'),
                    label: '次',
                    text: activeReps && editBuffer.isNotEmpty
                        ? editBuffer
                        : '$reps',
                    accented: done,
                    active: activeReps,
                    onTap: onSelectReps,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _MetricValueCell(
                    fieldKey: ValueKey('rpe-field-$setIndex'),
                    valueKey: ValueKey('rpe-value-$setIndex'),
                    label: 'RPE',
                    text: formatMetricValue(rpe),
                    accented: done,
                    active: false,
                    showChevron: true,
                    onTap: onRpe,
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 38,
                  height: 62,
                  child: IconButton.filled(
                    key: ValueKey('set-toggle-$setIndex'),
                    padding: EdgeInsets.zero,
                    style: IconButton.styleFrom(
                      backgroundColor: done || skipped
                          ? done
                                ? Colors.white
                                : _WorkoutColors.muted
                          : Colors.white,
                      foregroundColor: done || skipped
                          ? done
                                ? _WorkoutColors.success
                                : Colors.white
                          : _WorkoutColors.accent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: onToggle,
                    icon: Icon(skipped ? Icons.undo : Icons.check),
                  ),
                ),
                SizedBox(
                  width: 24,
                  height: 62,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    onPressed: onMenu,
                    icon: Icon(
                      Icons.more_horiz,
                      color: done ? Colors.white70 : AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
            for (
              var dropIndex = 0;
              dropIndex < set.dropSets.length;
              dropIndex++
            )
              Padding(
                padding: const EdgeInsets.only(left: 40, top: 6),
                child: _DropSetRow(
                  parentIndex: setIndex,
                  dropIndex: dropIndex,
                  drop: set.dropSets[dropIndex],
                  unit: unit,
                  accented: done,
                  activeWeight:
                      activeTarget?.matches(
                        exerciseIndex,
                        setIndex,
                        _SetField.weight,
                        set.dropSets[dropIndex].id,
                      ) ??
                      false,
                  activeReps:
                      activeTarget?.matches(
                        exerciseIndex,
                        setIndex,
                        _SetField.reps,
                        set.dropSets[dropIndex].id,
                      ) ??
                      false,
                  editBuffer: editBuffer,
                  onWeight: () => onDropWeight(set.dropSets[dropIndex].id),
                  onReps: () => onDropReps(set.dropSets[dropIndex].id),
                  onToggle: () => onDropToggle(set.dropSets[dropIndex].id),
                  onDelete: () => onDropDelete(set.dropSets[dropIndex].id),
                ),
              ),
            if (set.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 38, top: 5),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    set.note,
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(left: 38, top: 5),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '计划 ${formatWeightValue(set.planned.weightKg, unit)}${unit.label} × '
                  '${set.planned.reps} @${formatMetricValue(set.planned.rpe)}',
                  style: TextStyle(color: muted, fontSize: 11),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DropSetRow extends StatelessWidget {
  const _DropSetRow({
    required this.parentIndex,
    required this.dropIndex,
    required this.drop,
    required this.unit,
    required this.accented,
    required this.activeWeight,
    required this.activeReps,
    required this.editBuffer,
    required this.onWeight,
    required this.onReps,
    required this.onToggle,
    required this.onDelete,
  });

  final int parentIndex;
  final int dropIndex;
  final PerformedDropSet drop;
  final WeightUnit unit;
  final bool accented;
  final bool activeWeight;
  final bool activeReps;
  final String editBuffer;
  final VoidCallback onWeight;
  final VoidCallback onReps;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final weight = drop.weightKg ?? 0;
    final reps = drop.reps;
    return Container(
      key: ValueKey('drop-row-$parentIndex-$dropIndex'),
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
      decoration: BoxDecoration(
        color: accented
            ? Colors.white.withValues(alpha: 0.12)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accented
              ? Colors.white.withValues(alpha: 0.24)
              : _WorkoutColors.line,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accented
                  ? Colors.white.withValues(alpha: 0.18)
                  : AppColors.plateBlue.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              '递${dropIndex + 1}',
              style: AppType.dataSmall.copyWith(
                fontWeight: FontWeight.w800,
                color: accented ? Colors.white : AppColors.plateBlue,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _MetricValueCell(
              fieldKey: ValueKey('drop-weight-field-$parentIndex-$dropIndex'),
              valueKey: ValueKey('drop-weight-value-$parentIndex-$dropIndex'),
              label: unit.label,
              text: activeWeight && editBuffer.isNotEmpty
                  ? editBuffer
                  : (drop.weightKg == null
                        ? '--'
                        : formatWeightValue(weight, unit)),
              accented: accented,
              active: activeWeight,
              height: 46,
              onTap: onWeight,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _MetricValueCell(
              fieldKey: ValueKey('drop-reps-field-$parentIndex-$dropIndex'),
              valueKey: ValueKey('drop-reps-value-$parentIndex-$dropIndex'),
              label: '次',
              text: activeReps && editBuffer.isNotEmpty
                  ? editBuffer
                  : (reps == null ? '--' : '$reps'),
              accented: accented,
              active: activeReps,
              height: 46,
              onTap: onReps,
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 32,
            height: 46,
            child: IconButton.filled(
              key: ValueKey('drop-done-$parentIndex-$dropIndex'),
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                backgroundColor: drop.done
                    ? _WorkoutColors.success
                    : _WorkoutColors.line,
                foregroundColor: drop.done
                    ? Colors.white
                    : _WorkoutColors.muted,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              onPressed: onToggle,
              icon: const Icon(Icons.check, size: 18),
            ),
          ),
          SizedBox(
            width: 26,
            height: 46,
            child: IconButton(
              key: ValueKey('drop-delete-$parentIndex-$dropIndex'),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              onPressed: onDelete,
              icon: Icon(
                Icons.close,
                size: 18,
                color: accented ? Colors.white70 : _WorkoutColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricValueCell extends StatelessWidget {
  const _MetricValueCell({
    required this.fieldKey,
    required this.valueKey,
    required this.label,
    required this.text,
    required this.accented,
    required this.active,
    required this.onTap,
    this.showChevron = false,
    this.height = 62,
  });

  final Key fieldKey;
  final Key valueKey;
  final String label;
  final String text;
  final bool accented;
  final bool active;
  final bool showChevron;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MetricCell(
        fieldKey: fieldKey,
        valueKey: valueKey,
        label: label,
        accented: accented,
        active: active,
        showChevron: showChevron,
        height: height,
        lineColor: _WorkoutColors.line,
        mutedColor: _WorkoutColors.muted,
        child: Text(
          text,
          maxLines: 1,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'BarlowCondensed',
            fontSize: height < 56 ? 18 : 20,
            height: 1,
            fontWeight: FontWeight.w800,
            color: accented ? Colors.white : AppColors.ink,
          ),
        ),
      ),
    );
  }
}

class _RestTimerOverlay extends StatelessWidget {
  const _RestTimerOverlay({
    required this.remainingSeconds,
    required this.totalSeconds,
    required this.onAddTen,
    required this.onSubtractTen,
    required this.onFinish,
    required this.onClose,
  });

  final int remainingSeconds;
  final int totalSeconds;
  final VoidCallback onAddTen;
  final VoidCallback onSubtractTen;
  final VoidCallback onFinish;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final total = totalSeconds <= 0 ? 1 : totalSeconds;
    final progress = (remainingSeconds / total).clamp(0.0, 1.0);
    return GestureDetector(
      key: const ValueKey('rest-timer-overlay'),
      behavior: HitTestBehavior.opaque,
      onTap: onClose,
      child: ColoredBox(
        color: AppColors.carbon.withValues(alpha: 0.45),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              width: 320,
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '休息计时',
                    style: AppType.dataSmall.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.carbon,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: 214,
                    height: 214,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 10,
                            strokeCap: StrokeCap.round,
                            color: AppColors.loadingYellow,
                            backgroundColor: AppColors.surfaceMuted,
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _formatRestClock(remainingSeconds),
                              style: AppType.dataHero.copyWith(
                                fontSize: 58,
                                height: 1,
                                color: AppColors.carbon,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '目标 ${_formatRestClock(total)}',
                              style: AppType.dataSmall.copyWith(
                                color: AppColors.steel,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const ValueKey('rest-minus-ten'),
                          onPressed: onSubtractTen,
                          child: const Text('-10s'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          key: const ValueKey('rest-plus-ten'),
                          onPressed: onAddTen,
                          child: const Text('+10s'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          key: const ValueKey('rest-finish'),
                          onPressed: onFinish,
                          child: const Text('完成'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '点空白处收起，计时继续',
                    style: AppType.dataSmall.copyWith(color: AppColors.steel),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _formatRestClock(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final minutes = (safe ~/ 60).toString().padLeft(2, '0');
  final rest = (safe % 60).toString().padLeft(2, '0');
  return '$minutes:$rest';
}

/// Trims trailing zeros from a weight, rep or RPE value for display.
String formatMetricValue(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';

/// Half-step RPE picker shared by the workout page and the correction page.
Future<double?> showRpeSheet(BuildContext context, double current) {
  final normalized = ((current * 2).round() / 2).clamp(5.0, 10.0);
  return showModalBottomSheet<double>(
    context: context,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '选择 RPE',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var half = 10; half <= 20; half++)
                  ChoiceChip(
                    label: Text(
                      half.isEven ? '${half ~/ 2}' : '${half ~/ 2}.5',
                    ),
                    selected: half / 2 == normalized,
                    onSelected: (_) => Navigator.pop(context, half / 2),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
