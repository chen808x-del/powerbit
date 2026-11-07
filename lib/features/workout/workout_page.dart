import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../ai/plan_generation_service.dart';
import '../plan/plan_repository.dart';
import '../plan/training_plan.dart';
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

    final scaffold = Scaffold(
      backgroundColor: _WorkoutColors.background,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: _WorkoutHeader(
              elapsed: _formatElapsed(_workout!.elapsedAt(_clock)),
              timerRunning: _workout!.timerRunningSince != null,
              editingTitle: _editingTitle,
              titleController: _titleController,
              onToggleTimer: _toggleTrainingTimer,
              onEditTitle: () => setState(() => _editingTitle = true),
              onFinishTitle: _finishTitleEditing,
              onTitleSubmitted: (_) => _finishTitleEditing(),
              onBack: _leaveWorkout,
            ),
          ),
          Expanded(child: _buildOverview()),
          _WorkoutBottomBar(
            onMinimize: _minimize,
            onAddExercise: _busy ? null : _addExercise,
            onNotes: _writeWorkoutNotes,
            onSettings: _openWorkoutSettings,
          ),
        ],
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
    final completed = _workout!.exercises
        .expand((exercise) => exercise.sets)
        .where((set) => set.status == SetStatus.completed)
        .length;
    final total = _workout!.exercises
        .expand((exercise) => exercise.sets)
        .length;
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
                if (_session?.isDeload ?? false) const Chip(label: Text('减载周')),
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
              for (var index = 0; index < _workout!.exercises.length; index++)
                _ExerciseOverviewCard(
                  exercise: _workout!.exercises[index],
                  expanded: _expandedExerciseIds.contains(
                    _workout!.exercises[index].id,
                  ),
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
                  onSetChanged: (setIndex, value) =>
                      _updateSet(index, setIndex, value),
                  onSetToggle: (setIndex) {
                    final current = _workout!.exercises[index].sets[setIndex];
                    if (current.status == SetStatus.pending) {
                      _completeSet(index, setIndex);
                    } else {
                      _resetSet(index, setIndex);
                    }
                  },
                  onSetMenu: (setIndex) => _openSetMenu(index, setIndex),
                  onAddSet: () => _addSet(index),
                  onHistory: () =>
                      _showExerciseHistory(_workout!.exercises[index]),
                ),
          ],
        ),
        Positioned(
          right: 18,
          bottom: 18,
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
                ? _RestTimerBubble(
                    key: const ValueKey('rest-timer'),
                    remainingSeconds: _restRemainingSeconds,
                    totalSeconds: _restTotalSeconds,
                    onTap: _stopRestTimer,
                  )
                : const SizedBox.shrink(key: ValueKey('no-rest-timer')),
          ),
        ),
      ],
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
                child: const Text('返回'),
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

class _ExerciseOverviewCard extends StatelessWidget {
  const _ExerciseOverviewCard({
    required this.exercise,
    required this.expanded,
    required this.onOpen,
    required this.onSettings,
    required this.onNotesChanged,
    required this.onSetChanged,
    required this.onSetToggle,
    required this.onSetMenu,
    required this.onAddSet,
    required this.onHistory,
  });

  final PerformedExercise exercise;
  final bool expanded;
  final VoidCallback onOpen;
  final VoidCallback onSettings;
  final ValueChanged<String> onNotesChanged;
  final void Function(int index, PerformedSet set) onSetChanged;
  final ValueChanged<int> onSetToggle;
  final ValueChanged<int> onSetMenu;
  final VoidCallback onAddSet;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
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
                          '${exercise.sets.where((set) => set.status == SetStatus.completed).length}'
                          ' / ${exercise.sets.length} 组',
                          style: const TextStyle(color: _WorkoutColors.muted),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 5,
                          children: [
                            for (final set in exercise.sets)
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
                        TextFormField(
                          initialValue: exercise.notes,
                          decoration: const InputDecoration(
                            hintText: '点击输入动作备注',
                            prefixIcon: Icon(Icons.edit_outlined),
                          ),
                          onChanged: onNotesChanged,
                        ),
                        const SizedBox(height: 12),
                        for (
                          var setIndex = 0;
                          setIndex < exercise.sets.length;
                          setIndex++
                        )
                          _WorkoutSetRow(
                            setIndex: setIndex,
                            set: exercise.sets[setIndex],
                            onChanged: (value) => onSetChanged(setIndex, value),
                            onToggle: () => onSetToggle(setIndex),
                            onMenu: () => onSetMenu(setIndex),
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

class _WorkoutSetRow extends StatelessWidget {
  const _WorkoutSetRow({
    required this.setIndex,
    required this.set,
    required this.onChanged,
    required this.onToggle,
    required this.onMenu,
  });

  final int setIndex;
  final PerformedSet set;
  final ValueChanged<PerformedSet> onChanged;
  final VoidCallback onToggle;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final done = set.status == SetStatus.completed;
    final skipped = set.status == SetStatus.skipped;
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
                        : Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${setIndex + 1}',
                    style: AppType.data.copyWith(
                      fontSize: 18,
                      color: done ? Colors.white : AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _MetricValueField(
                    fieldKey: ValueKey('weight-field-$setIndex'),
                    inputKey: ValueKey('weight-input-$setIndex'),
                    valueKey: ValueKey('weight-value-$setIndex'),
                    value: set.actualWeightKg ?? set.planned.weightKg,
                    label: 'kg',
                    enabled: !done && !skipped,
                    accented: done,
                    onChanged: (value) =>
                        onChanged(set.copyWith(actualWeightKg: value)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _MetricValueField(
                    fieldKey: ValueKey('reps-field-$setIndex'),
                    inputKey: ValueKey('reps-input-$setIndex'),
                    valueKey: ValueKey('reps-value-$setIndex'),
                    value: (set.actualReps ?? set.planned.reps).toDouble(),
                    label: '次',
                    enabled: !done && !skipped,
                    accented: done,
                    onChanged: (value) =>
                        onChanged(set.copyWith(actualReps: value.round())),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _MetricValueField(
                    fieldKey: ValueKey('rpe-field-$setIndex'),
                    inputKey: ValueKey('rpe-input-$setIndex'),
                    valueKey: ValueKey('rpe-value-$setIndex'),
                    value: set.actualRpe ?? set.planned.rpe,
                    label: 'RPE',
                    enabled: !done && !skipped,
                    accented: done,
                    picker: _pickRpe,
                    onChanged: (value) =>
                        onChanged(set.copyWith(actualRpe: value)),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 38,
                  height: 62,
                  child: IconButton.filled(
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
            if (set.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 38, top: 5),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    set.note,
                    style: TextStyle(
                      color: done ? Colors.white70 : _WorkoutColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(left: 38, top: 5),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '计划 ${_format(set.planned.weightKg)}kg × '
                  '${set.planned.reps} @${_format(set.planned.rpe)}',
                  style: TextStyle(
                    color: done ? Colors.white70 : _WorkoutColors.muted,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _format(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';
}

class _MetricValueField extends StatefulWidget {
  const _MetricValueField({
    required this.fieldKey,
    required this.inputKey,
    required this.valueKey,
    required this.value,
    required this.label,
    required this.enabled,
    this.accented = false,
    required this.onChanged,
    this.picker,
  });

  final Key fieldKey;
  final Key inputKey;
  final Key valueKey;
  final double value;
  final String label;
  final bool enabled;
  final bool accented;
  final ValueChanged<double> onChanged;

  /// When set, the field is read-only and tapping opens a picker sheet.
  final Future<double?> Function(BuildContext context, double current)? picker;

  @override
  State<_MetricValueField> createState() => _MetricValueFieldState();
}

class _MetricValueFieldState extends State<_MetricValueField> {
  late final TextEditingController _controller = TextEditingController(
    text: _formatMetric(widget.value),
  );
  final FocusNode _focusNode = FocusNode();

  @override
  void didUpdateWidget(covariant _MetricValueField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value == oldWidget.value) return;
    // Editable fields own their text while focused; picker fields never do.
    if (widget.picker == null && _focusNode.hasFocus) return;
    final text = _formatMetric(widget.value);
    if (_controller.text != text) {
      _controller.text = text;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final picker = widget.picker;
    final interactive = widget.enabled;
    return _MetricCell(
      fieldKey: widget.fieldKey,
      valueKey: widget.valueKey,
      label: widget.label,
      accented: widget.accented,
      showChevron: picker != null,
      child: TextField(
        key: widget.inputKey,
        controller: _controller,
        focusNode: _focusNode,
        readOnly: !interactive || picker != null,
        canRequestFocus: picker == null,
        showCursor: picker == null && interactive,
        enableInteractiveSelection: picker == null,
        textAlign: TextAlign.center,
        textAlignVertical: TextAlignVertical.center,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        cursorColor: widget.accented ? Colors.white : _WorkoutColors.accent,
        strutStyle: const StrutStyle(
          fontFamily: 'BarlowCondensed',
          fontSize: 20,
          height: 1,
          forceStrutHeight: true,
        ),
        style: TextStyle(
          fontFamily: 'BarlowCondensed',
          fontSize: 20,
          height: 1,
          fontWeight: FontWeight.w800,
          color: widget.accented ? Colors.white : AppColors.ink,
        ),
        decoration: const InputDecoration(
          filled: false,
          isCollapsed: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          contentPadding: EdgeInsets.zero,
        ),
        onTap: picker == null || !interactive
            ? null
            : () async {
                final picked = await picker(context, widget.value);
                if (picked != null) widget.onChanged(picked);
              },
        onChanged: picker != null
            ? null
            : (text) {
                final parsed = double.tryParse(text);
                if (parsed != null) widget.onChanged(parsed);
              },
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.fieldKey,
    required this.valueKey,
    required this.label,
    required this.child,
    required this.accented,
    this.showChevron = false,
  });

  final Key fieldKey;
  final Key valueKey;
  final String label;
  final Widget child;
  final bool accented;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: fieldKey,
      height: 62,
      child: Container(
        decoration: BoxDecoration(
          color: accented
              ? Colors.white.withValues(alpha: 0.13)
              : _WorkoutColors.line.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: accented
                ? Colors.white.withValues(alpha: 0.3)
                : _WorkoutColors.line,
          ),
        ),
        child: Column(
          children: [
            SizedBox(
              height: 20,
              width: double.infinity,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: accented ? Colors.white : _WorkoutColors.muted,
                        fontSize: 11,
                        height: 1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (showChevron)
                    Positioned(
                      right: 2,
                      top: 4,
                      child: Icon(
                        Icons.arrow_drop_down,
                        size: 14,
                        color: accented ? Colors.white70 : _WorkoutColors.muted,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SizedBox(
                  key: valueKey,
                  height: 30,
                  width: double.infinity,
                  child: child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatMetric(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';

Future<double?> _pickRpe(BuildContext context, double current) {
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
