import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../ai/ai_guard.dart';
import '../plan/plan_repository.dart';
import '../plan/training_plan.dart';
import '../workout/workout_log.dart';
import '../workout/workout_repository.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final activePlan = ref.watch(activePlanProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
      children: [
        Text(
          '力量举助手',
          style: theme.textTheme.headlineLarge?.copyWith(
            fontWeight: FontWeight.w900,
            letterSpacing: -1,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          DateFormat('M月d日 EEEE').format(DateTime.now()),
          style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.steel),
        ),
        const SizedBox(height: 28),
        activePlan.when(
          loading: () => const _TodayCard(plan: null, loading: true),
          error: (error, stackTrace) => Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text('读取当前计划失败：$error'),
            ),
          ),
          data: (plan) => _TodayCard(plan: plan),
        ),
        const SizedBox(height: 18),
        Text(
          '快捷入口',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _QuickAction(
                icon: Icons.history,
                title: '训练日志',
                subtitle: '查看历史与统计',
                onTap: () => context.go('/journal'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _QuickAction(
                icon: Icons.calendar_month_outlined,
                title: '计划',
                subtitle: '预览与修改',
                onTap: () => context.go('/plan'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const Icon(Icons.sync, color: AppColors.ember),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '本地数据',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '未连接电脑 · 本地修改会先安全保存',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.steel,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TodayCard extends ConsumerWidget {
  const _TodayCard({required this.plan, this.loading = false});

  final TrainingPlan? plan;
  final bool loading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (loading) {
      return const SizedBox(
        height: 260,
        child: Card(child: Center(child: CircularProgressIndicator())),
      );
    }
    if (plan == null) {
      return _CardFrame(
        eyebrow: '今天',
        title: '还没有训练计划',
        description: '先完成目标和身体背景问答，再由 AI 生成周期化计划。',
        button: '制定计划',
        onPressed: () async {
          if (await ensureAiConfigured(context, ref) && context.mounted) {
            context.push('/plan/setup');
          }
        },
      );
    }

    final today = _dateOnly(DateTime.now());
    final todaySession = plan!.sessionOn(today);
    if (todaySession == null) {
      final next = plan!.sessions
          .where(
            (session) => !session.isSkipped && !session.date.isBefore(today),
          )
          .firstOrNull;
      return _CardFrame(
        eyebrow: '休息日',
        title: next == null ? '当前计划的训练已结束' : '今天没有训练安排',
        description: next == null
            ? '可以查看完整计划并准备下一周期。'
            : '下一次训练：${DateFormat('M月d日').format(next.date)} · ${next.exercises.map((item) => item.name).join('、')}',
        button: '查看计划',
        onPressed: () => context.go('/plan'),
      );
    }

    final workout = ref.watch(workoutBySessionProvider(todaySession.id));
    return workout.when(
      loading: () => const _TodayCard(plan: null, loading: true),
      error: (error, stackTrace) => _CardFrame(
        eyebrow: '训练',
        title: '读取训练状态失败',
        description: '$error',
        button: '查看计划',
        onPressed: () => context.go('/plan'),
      ),
      data: (value) {
        if (value?.status == WorkoutStatus.completed) {
          return _CardFrame(
            eyebrow: '今日已完成',
            title: '训练完成',
            description:
                '感受：${value?.feeling?.label ?? '未记录'}${value?.comment?.isNotEmpty == true ? ' · ${value!.comment}' : ''}',
            button: '查看训练计划',
            onPressed: () => context.go('/plan'),
          );
        }
        if (value?.status == WorkoutStatus.inProgress) {
          return _TrainingInProgressCard(
            workout: value!,
            onResume: () => context.push('/workout/${todaySession.id}'),
          );
        }
        return _CardFrame(
          eyebrow: '今天',
          title: todaySession.exercises.map((item) => item.name).join(' · '),
          description:
              '${todaySession.exercises.length}个动作 · ${todaySession.exercises.fold<int>(0, (sum, item) => sum + item.sets.length)}个正式组',
          button: '开始今天训练',
          onPressed: () => context.push('/workout/${todaySession.id}'),
        );
      },
    );
  }

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);
}

class _TrainingInProgressCard extends StatefulWidget {
  const _TrainingInProgressCard({
    required this.workout,
    required this.onResume,
  });

  final WorkoutLog workout;
  final VoidCallback onResume;

  @override
  State<_TrainingInProgressCard> createState() =>
      _TrainingInProgressCardState();
}

class _TrainingInProgressCardState extends State<_TrainingInProgressCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = DateTime.now().difference(
      widget.workout.startedAt.toLocal(),
    );
    final completed = widget.workout.exercises
        .expand((exercise) => exercise.sets)
        .where((set) => set.status == SetStatus.completed)
        .length;
    final total = widget.workout.exercises
        .expand((exercise) => exercise.sets)
        .length;
    return Card(
      color: const Color(0xFF1677FF),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '训练进行中',
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _formatElapsed(elapsed),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${widget.workout.title} · $completed/$total 组',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1677FF),
              ),
              onPressed: widget.onResume,
              child: const Text('返回训练'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatElapsed(Duration duration) {
    final safe = duration.isNegative ? Duration.zero : duration;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(safe.inHours)}:${two(safe.inMinutes.remainder(60))}:'
        '${two(safe.inSeconds.remainder(60))}';
  }
}

class _CardFrame extends StatelessWidget {
  const _CardFrame({
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.button,
    required this.onPressed,
  });

  final String eyebrow;
  final String title;
  final String description;
  final String button;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [Color(0xFF2A2521), Color(0xFF141210)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.bolt, color: AppColors.ember),
                const SizedBox(width: 8),
                Text(
                  eyebrow,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: Colors.white70,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Colors.white70,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: onPressed, child: Text(button)),
          ],
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: AppColors.ember, size: 28),
              const SizedBox(height: 20),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.steel,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
