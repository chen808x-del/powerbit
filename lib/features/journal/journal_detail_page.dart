import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../plan/plan_repository.dart';
import '../plan/training_plan.dart';
import '../workout/workout_correction_page.dart';
import '../workout/workout_log.dart';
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
      data: (workout) =>
          _JournalDetailView(date: date, workout: workout, session: session),
    );
  }
}

class _JournalDetailView extends StatelessWidget {
  const _JournalDetailView({
    required this.date,
    required this.workout,
    required this.session,
  });

  final DateTime date;
  final WorkoutLog? workout;
  final PlanSession? session;

  @override
  Widget build(BuildContext context) {
    final value = workout;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: const BackButton(),
        title: Text(DateFormat('yyyy年M月d日').format(date)),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: Icon(Icons.more_horiz),
          ),
        ],
      ),
      body: value == null
          ? _PlanOnly(session: session)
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
      bottomNavigationBar: value == null
          ? null
          : SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(18, 8, 18, 14),
              child: FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => WorkoutCorrectionPage(workout: value),
                  ),
                ),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('编辑训练记录'),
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
