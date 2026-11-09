import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/design/load_system.dart';
import '../../core/theme/app_theme.dart';
import '../ai/ai_guard.dart';
import '../journal/journal_detail_page.dart';
import '../plan/plan_repository.dart';
import '../plan/training_plan.dart';
import '../workout/workout_day_status.dart';
import '../workout/workout_log.dart';
import '../workout/workout_repository.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activePlan = ref.watch(activePlanProvider);
    final logs = ref.watch(workoutLogsProvider);

    return ListView(
      padding: appPagePadding(context, top: 16, bottom: 18),
      children: [
        AppPageHeader(title: _todayLabel(DateTime.now()), compact: true),
        const SizedBox(height: 14),
        activePlan.when(
          loading: () => const SizedBox(
            height: 220,
            child: Card(child: Center(child: CircularProgressIndicator())),
          ),
          error: (error, stackTrace) => Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Text('读取当前计划失败：$error'),
            ),
          ),
          data: (plan) =>
              _TodaySection(plan: plan, workouts: logs.value ?? const []),
        ),
        const SizedBox(height: 16),
        Text('快捷入口', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        SleeveSurface(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(
            children: [
              LoadedRow(
                icon: Icons.history,
                title: '训练日志',
                subtitle: '查看历史与统计',
                onTap: () => context.go('/journal'),
                color: AppColors.plateGreen,
              ),
              const Divider(),
              LoadedRow(
                icon: Icons.calendar_month_outlined,
                title: '计划',
                subtitle: '预览与修改',
                onTap: () => context.go('/plan'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const PlateDot(color: AppColors.plateGreen, size: 9),
            const SizedBox(width: 8),
            Text(
              '本地已保存 · 未连接电脑',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: AppColors.steel),
            ),
          ],
        ),
      ],
    );
  }
}

class _TodaySection extends StatelessWidget {
  const _TodaySection({required this.plan, required this.workouts});

  final TrainingPlan? plan;
  final List<WorkoutLog> workouts;

  @override
  Widget build(BuildContext context) {
    final entries = _todayEntries(plan, workouts);
    if (entries.isEmpty) {
      return _RestDayCard(plan: plan);
    }
    if (entries.length == 1) {
      return _SingleTodayCard(entry: entries.single);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('今日训练', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(width: 8),
            Text(
              '${entries.length} 场',
              style: const TextStyle(
                color: AppColors.steel,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _TodayEntryRow(
              entry: entry,
              onTap: () => _openEntry(context, entry),
            ),
          ),
      ],
    );
  }
}

Future<void> _openEntry(BuildContext context, _TodayEntry entry) async {
  final workout = entry.workout;
  if (workout != null && workout.status == WorkoutStatus.completed) {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) =>
            JournalDetailPage(date: workout.date, workoutId: workout.id),
      ),
    );
    return;
  }
  final session = entry.session;
  if (session != null) {
    context.push('/workout/${session.id}');
    return;
  }
  if (workout != null) {
    context.push('/workout-log/${workout.id}');
  }
}

class _TodayEntry {
  const _TodayEntry({this.session, this.workout});

  final PlanSession? session;
  final WorkoutLog? workout;

  bool get completed {
    final workout = this.workout;
    return workout != null && workout.status == WorkoutStatus.completed;
  }

  bool get inProgress => workout?.status == WorkoutStatus.inProgress;

  /// Today's workout counts as done once every working set is ticked.
  bool get allSetsDone {
    final workout = this.workout;
    return workout != null && allWorkingSetsDone(workout);
  }

  String get title {
    final session = this.session;
    if (session != null && session.exercises.isNotEmpty) {
      return session.exercises.map((item) => item.name).join(' · ');
    }
    final workout = this.workout;
    if (workout != null && workout.title.trim().isNotEmpty) {
      return workout.title;
    }
    return '力量举训练';
  }

  String get subtitle {
    final session = this.session;
    if (session != null) {
      final sets = session.exercises.fold<int>(
        0,
        (sum, item) => sum + item.sets.length,
      );
      return '${session.exercises.length} 个动作 · $sets 个正式组';
    }
    final workout = this.workout;
    if (workout == null) return '';
    final sets = workout.exercises.fold<int>(
      0,
      (sum, item) => sum + item.sets.length,
    );
    return '${workout.exercises.length} 个动作 · $sets 组';
  }

  String get actionLabel => completed || allSetsDone
      ? '查看'
      : inProgress
      ? '继续'
      : '开始';
}

class _SingleTodayCard extends ConsumerWidget {
  const _SingleTodayCard({required this.entry});

  final _TodayEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workout = entry.workout;
    if (workout != null && (entry.completed || entry.allSetsDone)) {
      return _CardFrame(
        accent: AppColors.plateGreen,
        eyebrow: '今日已完成',
        title: '训练完成',
        description:
            '感受：${workout.feeling?.label ?? '未记录'}'
            '${workout.comment?.isNotEmpty == true ? ' · ${workout.comment}' : ''}',
        button: '查看训练记录',
        onPressed: () => _openEntry(context, entry),
        segments: _WorkingSetSegments.fromWorkout(workout),
      );
    }
    if (workout != null && workout.status == WorkoutStatus.inProgress) {
      return _TrainingInProgressCard(
        workout: workout,
        onResume: () => _openEntry(context, entry),
      );
    }
    return _CardFrame(
      accent: AppColors.plateBlue,
      eyebrow: '今天',
      title: entry.title,
      description: entry.subtitle,
      button: '开始今天训练',
      onPressed: () => _openEntry(context, entry),
      segments: entry.session == null
          ? null
          : _WorkingSetSegments.fromPlanned(_todayWorkingSets(entry)),
    );
  }
}

class _RestDayCard extends ConsumerWidget {
  const _RestDayCard({required this.plan});

  final TrainingPlan? plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (plan == null) {
      return _CardFrame(
        accent: AppColors.plateBlue,
        eyebrow: '今天',
        title: '还没有训练计划',
        description: '先完成目标和身体背景问答，再由 AI 生成周期化计划。',
        button: '制定计划',
        onPressed: () => _startPlanSetup(context, ref),
      );
    }
    final today = _dateOnly(DateTime.now());
    final next = plan!.sessions
        .where((session) => !session.isSkipped && !session.date.isBefore(today))
        .firstOrNull;
    return _CardFrame(
      accent: AppColors.loadingYellow,
      eyebrow: '休息日',
      title: next == null ? '当前计划的训练已结束' : '今天没有训练安排',
      description: next == null
          ? '可以查看完整计划并准备下一周期。'
          : '下一次训练：${DateFormat('M月d日').format(next.date)} · '
                '${next.exercises.map((item) => item.name).join('、')}',
      button: '查看计划',
      onPressed: () => context.go('/plan'),
    );
  }

  Future<void> _startPlanSetup(BuildContext context, WidgetRef ref) async {
    if (await ensureAiConfigured(context, ref) && context.mounted) {
      context.push('/plan/setup');
    }
  }
}

/// How many working sets a training has and how many of them are done.
class _WorkingSetSegments {
  const _WorkingSetSegments({required this.total, required this.completed});

  factory _WorkingSetSegments.fromWorkout(WorkoutLog workout) {
    final working = [
      for (final exercise in workout.exercises)
        for (final set in exercise.sets)
          if (set.isWorking) set,
    ];
    return _WorkingSetSegments(
      total: working.length,
      completed: working
          .where((set) => set.status == SetStatus.completed)
          .length,
    );
  }

  factory _WorkingSetSegments.fromPlanned(Iterable<PlannedSet>? sets) {
    final values = sets?.toList() ?? const <PlannedSet>[];
    return _WorkingSetSegments(total: values.length, completed: 0);
  }

  final int total;
  final int completed;
}

/// One cell per working set; completed sets fill in.
class _SetSegmentTrack extends StatelessWidget {
  const _SetSegmentTrack({
    required this.segments,
    required this.color,
    required this.trackColor,
  });

  final _WorkingSetSegments segments;
  final Color color;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    final total = segments.total.clamp(1, 60);
    final filled = segments.completed.clamp(0, total);
    return Semantics(
      label: '完成组数',
      value: '$filled/$total',
      child: Row(
        key: const ValueKey('home-set-segments'),
        children: [
          for (var index = 0; index < total; index++) ...[
            if (index > 0) const SizedBox(width: 3),
            Expanded(
              child: Container(
                height: 8,
                decoration: BoxDecoration(
                  color: index < filled ? color : trackColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Iterable<PlannedSet>? _todayWorkingSets(_TodayEntry entry) {
  final session = entry.session;
  if (session == null) return null;
  return [for (final exercise in session.exercises) ...exercise.sets];
}

class _TodayEntryRow extends StatelessWidget {
  const _TodayEntryRow({required this.entry, required this.onTap});

  final _TodayEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = entry.completed
        ? AppColors.plateGreen
        : entry.inProgress
        ? AppColors.loadingYellow
        : AppColors.plateBlue;
    return SleeveSurface(
      accent: accent,
      radius: 16,
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  entry.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.steel, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: accent == AppColors.loadingYellow
                  ? AppColors.carbon
                  : Colors.white,
              minimumSize: const Size(72, 38),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            onPressed: onTap,
            child: Text(entry.actionLabel),
          ),
        ],
      ),
    );
  }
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
    final elapsed = widget.workout.elapsedAt(DateTime.now());
    final working = [
      for (final exercise in widget.workout.exercises)
        for (final set in exercise.sets)
          if (set.isWorking) set,
    ];
    final completed = working
        .where((set) => set.status == SetStatus.completed)
        .length;
    final total = working.length;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.carbon,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.darkSurfaceMuted),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 6, color: AppColors.plateBlue),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const PlateDot(color: AppColors.loadingYellow),
                        const SizedBox(width: 8),
                        const Text(
                          '训练进行中',
                          style: TextStyle(
                            color: Colors.white70,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '$completed/$total',
                          style: AppType.data.copyWith(
                            color: Colors.white,
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _formatElapsed(elapsed),
                      style: AppType.dataHero.copyWith(
                        color: Colors.white,
                        fontSize: 40,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.workout.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    _SetSegmentTrack(
                      segments: _WorkingSetSegments(
                        total: total,
                        completed: completed,
                      ),
                      color: AppColors.plateGreen,
                      trackColor: AppColors.darkSurfaceMuted,
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: 150,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppColors.carbon,
                          minimumSize: const Size(120, 46),
                        ),
                        onPressed: widget.onResume,
                        child: const Text('返回训练'),
                      ),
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
    required this.accent,
    this.segments,
  });

  final String eyebrow;
  final String title;
  final String description;
  final String button;
  final VoidCallback onPressed;
  final Color accent;
  final _WorkingSetSegments? segments;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.carbon,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.darkSurfaceMuted),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 6, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        PlateDot(color: accent),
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
                    const SizedBox(height: 12),
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white70,
                        height: 1.45,
                      ),
                    ),
                    if (segments != null && segments!.total > 0) ...[
                      const SizedBox(height: 12),
                      _SetSegmentTrack(
                        segments: segments!,
                        color: accent,
                        trackColor: AppColors.darkSurfaceMuted,
                      ),
                    ],
                    const SizedBox(height: 14),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.carbon,
                        minimumSize: const Size(120, 46),
                      ),
                      onPressed: onPressed,
                      child: Text(button),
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

List<_TodayEntry> _todayEntries(TrainingPlan? plan, List<WorkoutLog> workouts) {
  final today = _dateOnly(DateTime.now());
  final sessions = [
    for (final session in plan?.sessions ?? const <PlanSession>[])
      if (!session.isSkipped && _sameDay(session.date, today)) session,
  ];
  final sessionIds = {for (final session in sessions) session.id};
  final entries = <_TodayEntry>[];
  for (final session in sessions) {
    WorkoutLog? match;
    for (final workout in workouts) {
      if (workout.sessionId != session.id) continue;
      match ??= workout;
      if (workout.status == WorkoutStatus.completed) {
        match = workout;
        break;
      }
    }
    entries.add(_TodayEntry(session: session, workout: match));
  }
  final extras = [
    for (final workout in workouts)
      if (_sameDay(workout.date, today) &&
          !sessionIds.contains(workout.sessionId))
        workout,
  ]..sort((a, b) => b.startedAt.compareTo(a.startedAt));
  for (final workout in extras) {
    entries.add(_TodayEntry(workout: workout));
  }
  return entries;
}

const _weekdayLabels = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];

String _todayLabel(DateTime value) =>
    '${value.month}月${value.day}日 ${_weekdayLabels[value.weekday - 1]}';

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
