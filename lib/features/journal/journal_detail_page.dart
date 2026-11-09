import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../plan/plan_day_editor_page.dart';
import '../plan/plan_repository.dart';
import '../plan/training_plan.dart';
import '../workout/workout_copy_service.dart';
import '../workout/workout_correction_page.dart';
import '../workout/workout_log.dart';
import '../workout/workout_page.dart';
import '../workout/workout_repository.dart';
import 'body_parts.dart';

class JournalDetailPage extends ConsumerWidget {
  const JournalDetailPage({super.key, required this.date, this.workoutId});

  final DateTime date;
  final String? workoutId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workoutState = workoutId == null
        ? const AsyncValue<WorkoutLog?>.data(null)
        : ref.watch(workoutByIdProvider(workoutId!));
    final plan = ref.watch(activePlanProvider).value;
    final session = plan?.sessionOn(date);

    return workoutState.when(
      loading: () => Scaffold(
        appBar: AppBar(title: Text(DateFormat('yyyy年M月d日').format(date))),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, stackTrace) => Scaffold(
        appBar: AppBar(title: Text(DateFormat('yyyy年M月d日').format(date))),
        body: Center(child: Text('读取训练失败：$error')),
      ),
      data: (workout) => _JournalDetailView(
        date: date,
        workout: workout,
        session: session,
        onEdit: () => _edit(context, ref, plan, session, workout),
        onCopy: () => _copyToDate(context, ref, plan, session, workout),
        onDelete: workout == null
            ? null
            : () => _deleteWorkout(context, ref, workout),
        onAddTraining: () => _addTraining(context, ref),
      ),
    );
  }

  Future<void> _deleteWorkout(
    BuildContext context,
    WidgetRef ref,
    WorkoutLog workout,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除本次训练？'),
        content: const Text('这次训练记录将从日志中移除，当天计划保留。此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.collarRed),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    ref.read(workoutRepositoryProvider).delete(workout.id);
    ref.invalidate(workoutLogsProvider);
    ref.invalidate(workoutByIdProvider(workout.id));
    ref.invalidate(workoutBySessionProvider(workout.sessionId));
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop(true);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('已删除本次训练')));
  }

  Future<void> _addTraining(BuildContext context, WidgetRef ref) async {
    final plan = ref.read(activePlanProvider).value;
    final workout = ref
        .read(workoutRepositoryProvider)
        .createBlank(date: date, plan: plan);
    ref.invalidate(workoutLogsProvider);
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => WorkoutPage(workoutId: workout.id),
      ),
    );
    ref.invalidate(workoutLogsProvider);
    if (!context.mounted) return;
    // The workout page may have minimized straight to the home tab, which
    // already removed this day page: popping again would empty the stack.
    if (ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.of(context).pop(true);
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    TrainingPlan? plan,
    PlanSession? session,
    WorkoutLog? workout,
  ) async {
    if (workout != null) {
      if (workout.exercises.isEmpty) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('还没有动作，先添加动作吧')));
        return;
      }
      final changed = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (context) => WorkoutCorrectionPage(
            workout: workout,
            planExerciseNames:
                session?.exercises
                    .map((exercise) => exercise.name)
                    .toList(growable: false) ??
                const [],
          ),
        ),
      );
      if (changed == true) ref.invalidate(workoutByIdProvider(workout.id));
      return;
    }
    if (plan == null || session == null) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) =>
            PlanDayEditorPage(plan: plan, sessionId: session.id),
      ),
    );
    if (changed == true) ref.invalidate(activePlanProvider);
  }

  Future<void> _copyToDate(
    BuildContext context,
    WidgetRef ref,
    TrainingPlan? plan,
    PlanSession? session,
    WorkoutLog? workout,
  ) async {
    if (workout == null && (plan == null || session == null)) return;
    final selected = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime.now().subtract(const Duration(days: 3650)),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
      helpText: '选择复制到哪一天',
      confirmText: '选择',
      cancelText: '取消',
    );
    if (selected == null || !context.mounted) return;

    final targetDate = DateTime(selected.year, selected.month, selected.day);
    final targets = _copyTargets(ref, plan, targetDate);
    var action = _CopyAction.addAnother;
    _CopyTarget? overwriteTarget;
    if (targets.isNotEmpty) {
      action =
          await showDialog<_CopyAction>(
            context: context,
            builder: (context) => SimpleDialog(
              title: Text('${selected.month}月${selected.day}日已有训练'),
              children: [
                SimpleDialogOption(
                  onPressed: () =>
                      Navigator.pop(context, _CopyAction.overwrite),
                  child: const ListTile(
                    leading: Icon(Icons.swap_horiz),
                    title: Text('覆盖当天计划'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                SimpleDialogOption(
                  onPressed: () =>
                      Navigator.pop(context, _CopyAction.addAnother),
                  child: const ListTile(
                    leading: Icon(Icons.add),
                    title: Text('新增一练'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context),
                  child: const ListTile(
                    leading: Icon(Icons.close),
                    title: Text('取消'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          ) ??
          _CopyAction.cancel;
      if (action == _CopyAction.cancel || !context.mounted) return;
      if (action == _CopyAction.overwrite) {
        overwriteTarget = targets.length == 1
            ? targets.single
            : await showModalBottomSheet<_CopyTarget>(
                context: context,
                builder: (context) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(18),
                        child: Text(
                          '选择要覆盖哪一场训练',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      for (final target in targets)
                        ListTile(
                          leading: Icon(
                            target.workout != null
                                ? Icons.fitness_center
                                : Icons.calendar_today_outlined,
                          ),
                          title: Text(target.displayTitle),
                          onTap: () => Navigator.pop(context, target),
                        ),
                    ],
                  ),
                ),
              );
        if (overwriteTarget == null || !context.mounted) return;
      }
    }

    final copyService = ref.read(workoutCopyServiceProvider);
    final repository = ref.read(workoutRepositoryProvider);
    final sourceSession = workout == null
        ? session!
        : copyService.sourceFromWorkout(workout);
    PlanSession? targetSession;
    WorkoutLog? targetWorkout;
    if (overwriteTarget != null) {
      targetSession = overwriteTarget.session;
      targetWorkout = overwriteTarget.workout;
    }

    var linkedSessionId = targetSession?.id ?? targetWorkout?.sessionId;
    PlanSession? planSessionToAdd;
    if (action == _CopyAction.addAnother && plan != null) {
      planSessionToAdd = copyService.newPlanSession(
        plan: plan,
        source: sourceSession,
        targetDate: targetDate,
      );
      linkedSessionId = planSessionToAdd.id;
    }

    if (plan != null && targetSession != null) {
      final sessions = [
        for (final item in plan.sessions)
          if (item.id == targetSession.id)
            copyService.copyPlanSession(
              target: targetSession,
              source: sourceSession,
              targetDate: targetDate,
            )
          else
            item,
      ];
      await ref
          .read(planRepositoryProvider)
          .updatePlan(
            plan.copyWith(
              sessions: sessions,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
      ref.invalidate(activePlanProvider);
      ref.invalidate(trainingPlansProvider);
    } else if (planSessionToAdd != null) {
      await ref
          .read(planRepositoryProvider)
          .updatePlan(
            plan!.copyWith(
              sessions: [...plan.sessions, planSessionToAdd],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
      ref.invalidate(activePlanProvider);
      ref.invalidate(trainingPlansProvider);
    }

    final copied = workout == null
        ? copyService.fromSession(
            plan: plan!,
            source: sourceSession,
            targetDate: targetDate,
            id: targetWorkout?.id,
            sessionId: linkedSessionId,
          )
        : copyService.fromWorkout(
            source: workout,
            targetDate: targetDate,
            id: targetWorkout?.id,
            sessionId: linkedSessionId,
            planId: targetSession != null
                ? plan!.id
                : targetWorkout?.planId ?? plan?.id,
          );
    repository.save(copied);
    ref.invalidate(workoutLogsProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              action == _CopyAction.overwrite
                  ? '已覆盖${selected.month}月${selected.day}日的训练'
                  : '已将训练复制到${selected.month}月${selected.day}日',
            ),
          ),
        );
    }
  }

  List<_CopyTarget> _copyTargets(
    WidgetRef ref,
    TrainingPlan? plan,
    DateTime date,
  ) {
    final targetWorkouts = ref
        .read(workoutRepositoryProvider)
        .list()
        .where(
          (workout) =>
              workout.date.year == date.year &&
              workout.date.month == date.month &&
              workout.date.day == date.day,
        )
        .toList();
    final linkedSessionIds = targetWorkouts
        .map((workout) => workout.sessionId)
        .toSet();
    final targetSessions = (plan?.sessions ?? const <PlanSession>[])
        .where(
          (session) =>
              session.date.year == date.year &&
              session.date.month == date.month &&
              session.date.day == date.day &&
              !linkedSessionIds.contains(session.id),
        )
        .toList();
    return [
      for (final workout in targetWorkouts)
        _CopyTarget(
          workout: workout,
          session: _linkedSession(plan, workout.sessionId),
        ),
      for (final session in targetSessions)
        _CopyTarget(
          session: session,
          title:
              '计划 · ${session.exercises.map((exercise) => exercise.name).join(' · ')}',
        ),
    ];
  }

  PlanSession? _linkedSession(TrainingPlan? plan, String sessionId) {
    for (final session in plan?.sessions ?? const <PlanSession>[]) {
      if (session.id == sessionId) return session;
    }
    return null;
  }
}

enum _CopyAction { overwrite, addAnother, cancel }

class _CopyTarget {
  const _CopyTarget({this.workout, this.session, this.title = ''});

  final WorkoutLog? workout;
  final PlanSession? session;
  final String title;

  String get displayTitle => title.isNotEmpty
      ? title
      : workout == null
      ? '计划训练'
      : '${workout!.title} · '
            '${workout!.exercises.map((exercise) => exercise.name).join(' · ')}';
}

class _JournalDetailView extends StatelessWidget {
  const _JournalDetailView({
    required this.date,
    required this.workout,
    required this.session,
    required this.onEdit,
    required this.onCopy,
    required this.onDelete,
    required this.onAddTraining,
  });

  final DateTime date;
  final WorkoutLog? workout;
  final PlanSession? session;
  final VoidCallback onEdit;
  final VoidCallback onCopy;
  final VoidCallback? onDelete;
  final VoidCallback onAddTraining;

  @override
  Widget build(BuildContext context) {
    final value = workout;
    final hasDayContent = value != null || session != null;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: const BackButton(),
        title: Text(DateFormat('yyyy年M月d日').format(date)),
        actions: [
          if (hasDayContent)
            PopupMenuButton<_JournalAction>(
              tooltip: '训练日操作',
              onSelected: (action) {
                switch (action) {
                  case _JournalAction.edit:
                    onEdit();
                  case _JournalAction.copy:
                    onCopy();
                  case _JournalAction.delete:
                    onDelete?.call();
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: _JournalAction.edit,
                  child: ListTile(
                    leading: Icon(Icons.edit_outlined),
                    title: Text('编辑'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem(
                  value: _JournalAction.copy,
                  child: ListTile(
                    leading: Icon(Icons.copy_outlined),
                    title: Text('复制到某日'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                if (value != null)
                  const PopupMenuItem(
                    value: _JournalAction.delete,
                    child: ListTile(
                      leading: Icon(
                        Icons.delete_outline,
                        color: AppColors.collarRed,
                      ),
                      title: Text(
                        '删除本次训练',
                        style: TextStyle(color: AppColors.collarRed),
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
              ],
            ),
        ],
      ),
      body: value == null
          ? (session == null
                ? _EmptyDay(onAddTraining: onAddTraining)
                : _PlanOnly(session: session))
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 110),
              children: [
                _SummaryHeader(workout: value),
                if (BodyParts.forWorkout(value).isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final part in BodyParts.forWorkout(value))
                        Chip(
                          label: Text(part),
                          backgroundColor: AppColors.ink,
                          labelStyle: const TextStyle(color: Colors.white),
                          side: BorderSide.none,
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                for (final exercise in value.exercises) ...[
                  _ExerciseHistoryCard(exercise: exercise),
                  const SizedBox(height: 16),
                ],
                _ReviewCard(workout: value),
                if (session != null) ...[
                  const SizedBox(height: 16),
                  _PlanComparison(session: session!),
                ],
              ],
            ),
    );
  }
}

enum _JournalAction { edit, copy, delete }

class _EmptyDay extends StatelessWidget {
  const _EmptyDay({required this.onAddTraining});

  final VoidCallback onAddTraining;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.plateBlue.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.fitness_center,
                size: 34,
                color: AppColors.plateBlue,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '当日没有进行训练',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 22),
            FilledButton(onPressed: onAddTraining, child: const Text('添加训练')),
          ],
        ),
      ),
    );
  }
}

class _SummaryHeader extends StatelessWidget {
  const _SummaryHeader({required this.workout});

  final WorkoutLog workout;

  @override
  Widget build(BuildContext context) {
    final volume = workoutVolume(workout);
    final duration = _duration(workout);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${volume.round()} kg',
                style: AppType.dataHero.copyWith(
                  fontSize: 40,
                  color: AppColors.plateGreen,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                duration == null
                    ? '完成容量'
                    : '完成容量 · ${_formatDuration(duration)}',
                style: const TextStyle(color: AppColors.steel),
              ),
            ],
          ),
        ),
        Text(
          DateFormat('yyyy年M月d日').format(workout.date),
          style: const TextStyle(color: AppColors.steel),
        ),
      ],
    );
  }

  Duration? _duration(WorkoutLog workout) {
    if (workout.elapsedSeconds > 0) {
      return Duration(seconds: workout.elapsedSeconds);
    }
    final completedAt = workout.completedAt;
    if (completedAt == null) return null;
    final duration = completedAt.difference(workout.startedAt);
    return duration.isNegative ? null : duration;
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    if (hours > 0) return '$hours小时$minutes分钟';
    return '$minutes分钟';
  }
}

class _ExerciseHistoryCard extends StatelessWidget {
  const _ExerciseHistoryCard({required this.exercise});

  final PerformedExercise exercise;

  @override
  Widget build(BuildContext context) {
    final volume = exerciseVolume(exercise);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          children: [
            Row(
              children: [
                _PartIcon(type: exercise.type),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        exercise.name,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${volume.round()} 容量',
                        style: AppType.data.copyWith(color: AppColors.steel),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (var index = 0; index < exercise.sets.length; index++)
              _HistorySetRow(index: index, set: exercise.sets[index]),
            if (exercise.notes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  exercise.notes,
                  style: const TextStyle(color: AppColors.steel),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HistorySetRow extends StatelessWidget {
  const _HistorySetRow({required this.index, required this.set});

  final int index;
  final PerformedSet set;

  @override
  Widget build(BuildContext context) {
    final completed = set.status == SetStatus.completed;
    final skipped = set.status == SetStatus.skipped;
    final weight = completed
        ? set.actualWeightKg ?? set.planned.weightKg
        : set.planned.weightKg;
    final reps = completed
        ? set.actualReps ?? set.planned.reps
        : set.planned.reps;
    final rpe = completed ? set.actualRpe ?? set.planned.rpe : set.planned.rpe;
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: completed
            ? AppColors.plateGreen.withValues(alpha: 0.1)
            : AppColors.steel.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '${index + 1}',
              style: const TextStyle(color: AppColors.steel),
            ),
          ),
          Expanded(
            child: Text(
              skipped
                  ? '跳过本组'
                  : '${_number(weight)} kg × $reps 次 · RPE ${_number(rpe)}',
              style: TextStyle(
                fontFamily: 'BarlowCondensed',
                fontSize: 15,
                fontWeight: completed ? FontWeight.w700 : FontWeight.w500,
                color: skipped
                    ? AppColors.steel
                    : completed
                    ? AppColors.ink
                    : AppColors.steel,
              ),
            ),
          ),
          Icon(
            completed
                ? Icons.check
                : skipped
                ? Icons.redo
                : Icons.remove,
            color: completed ? AppColors.plateGreen : AppColors.steel,
            size: 19,
          ),
        ],
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.workout});

  final WorkoutLog workout;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '训练感受：${workout.feeling?.label ?? '未记录'}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (workout.comment?.isNotEmpty == true) ...[
              const SizedBox(height: 6),
              Text(
                workout.comment!,
                style: const TextStyle(color: AppColors.steel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlanComparison extends StatelessWidget {
  const _PlanComparison({required this.session});

  final PlanSession session;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        title: const Text(
          '当日计划',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        children: [
          for (final exercise in session.exercises)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${exercise.name} · '
                  '${exercise.sets.map((set) => '${_number(set.weightKg)}kg×${set.reps}@${_number(set.rpe)}').join(' / ')}',
                  style: const TextStyle(color: AppColors.steel),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PlanOnly extends StatelessWidget {
  const _PlanOnly({required this.session});

  final PlanSession? session;

  @override
  Widget build(BuildContext context) {
    if (session == null) {
      return const Center(child: Text('这一天没有计划或训练记录。'));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
      children: [
        const Text(
          '当日计划',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 16),
        for (final exercise in session!.exercises)
          _PlannedExerciseCard(exercise: exercise),
      ],
    );
  }
}

class _PlannedExerciseCard extends StatelessWidget {
  const _PlannedExerciseCard({required this.exercise});

  final PlanExercise exercise;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          children: [
            Row(
              children: [
                _PartIcon(type: exercise.type),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        exercise.name,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '0 容量',
                        style: AppType.dataSmall.copyWith(
                          color: AppColors.steel,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (var index = 0; index < exercise.sets.length; index++)
              _PlannedSetRow(
                key: ValueKey('planned-set-${exercise.id}-$index'),
                index: index,
                set: exercise.sets[index],
              ),
            if (exercise.notes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    exercise.notes,
                    style: const TextStyle(color: AppColors.steel),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlannedSetRow extends StatelessWidget {
  const _PlannedSetRow({super.key, required this.index, required this.set});

  final int index;
  final PlannedSet set;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.steel.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '${index + 1}',
              style: const TextStyle(color: AppColors.steel),
            ),
          ),
          Expanded(
            child: Text(
              '${_number(set.weightKg)} kg × ${set.reps} 次 · '
              'RPE ${_number(set.rpe)}',
              style: const TextStyle(
                fontFamily: 'BarlowCondensed',
                color: AppColors.ink,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Icon(Icons.remove, color: AppColors.steel, size: 19),
        ],
      ),
    );
  }
}

class _PartIcon extends StatelessWidget {
  const _PartIcon({required this.type});

  final LiftType type;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 28,
      backgroundColor: AppColors.ember.withValues(alpha: 0.1),
      child: Icon(switch (type) {
        LiftType.squat => Icons.accessibility_new,
        LiftType.bench => Icons.airline_seat_flat,
        LiftType.deadlift => Icons.fitness_center,
        LiftType.accessory => Icons.sports_gymnastics,
      }, color: AppColors.ember),
    );
  }
}

String _number(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';
