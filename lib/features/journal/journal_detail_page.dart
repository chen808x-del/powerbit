import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../plan/plan_repository.dart';
import '../plan/training_plan.dart';
import '../workout/workout_correction_page.dart';
import '../workout/workout_log.dart';
import '../workout/workout_repository.dart';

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

    return Scaffold(
      appBar: AppBar(title: Text(DateFormat('yyyy年M月d日').format(date))),
      body: workoutState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(child: Text('读取训练失败：$error')),
        data: (workout) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (session == null && workout == null)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('这一天没有计划或训练记录。'),
                ),
              ),
            if (session != null) _PlanSummary(session: session),
            if (workout != null) ...[
              const SizedBox(height: 14),
              _WorkoutSummary(workout: workout),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) =>
                        WorkoutCorrectionPage(workout: workout),
                  ),
                ),
                child: const Text('纠正记录'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlanSummary extends StatelessWidget {
  const _PlanSummary({required this.session});

  final PlanSession session;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '当日计划',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            for (final exercise in session.exercises)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '${exercise.name} · ${exercise.sets.map((set) => '${_number(set.weightKg)}kg×${set.reps}@${_number(set.rpe)}').join(' / ')}',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WorkoutSummary extends StatelessWidget {
  const _WorkoutSummary({required this.workout});

  final WorkoutLog workout;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  '实际训练',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                Text(switch (workout.status) {
                  WorkoutStatus.completed => '已完成',
                  WorkoutStatus.inProgress => '进行中',
                  WorkoutStatus.abandoned => '未完成',
                }, style: const TextStyle(color: AppColors.ember)),
              ],
            ),
            const SizedBox(height: 10),
            for (final exercise in workout.exercises)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      exercise.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    for (var index = 0; index < exercise.sets.length; index++)
                      Text(
                        '第${index + 1}组：${exercise.sets[index].status == SetStatus.completed
                            ? '${_number(exercise.sets[index].actualWeightKg ?? exercise.sets[index].planned.weightKg)}kg×${exercise.sets[index].actualReps ?? exercise.sets[index].planned.reps}@${_number(exercise.sets[index].actualRpe ?? exercise.sets[index].planned.rpe)}'
                            : exercise.sets[index].status == SetStatus.skipped
                            ? '跳过'
                            : '未完成'}',
                        style: const TextStyle(color: AppColors.steel),
                      ),
                  ],
                ),
              ),
            const Divider(),
            Text('训练感受：${workout.feeling?.label ?? '未记录'}'),
            if (workout.comment?.isNotEmpty == true) ...[
              const SizedBox(height: 6),
              Text('补充：${workout.comment}'),
            ],
            if (workout.updatedAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '最近修改：${DateFormat('M月d日 HH:mm').format(workout.updatedAt!.toLocal())}',
                  style: const TextStyle(color: AppColors.steel, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _number(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';
