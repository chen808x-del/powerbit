import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../plan/plan_repository.dart';
import '../plan/training_plan.dart';
import '../workout/workout_day_status.dart';
import '../workout/workout_log.dart';
import '../workout/workout_repository.dart';
import 'body_parts.dart';
import 'journal_detail_page.dart';
import 'training_stats_view.dart';

class JournalPage extends StatelessWidget {
  const JournalPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: DefaultTabController(
          length: 2,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: TabBar(
                  tabs: [
                    Tab(text: '历史'),
                    Tab(text: '统计'),
                  ],
                  indicatorSize: TabBarIndicatorSize.label,
                  indicatorWeight: 4,
                  indicatorColor: AppColors.plateBlue,
                  labelStyle: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                  unselectedLabelStyle: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Divider(height: 1),
              const Expanded(
                child: TabBarView(
                  children: [HistoryView(), TrainingStatsView()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HistoryView extends ConsumerStatefulWidget {
  const HistoryView({super.key});

  @override
  ConsumerState<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends ConsumerState<HistoryView> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final workouts = ref.watch(workoutLogsProvider);
    final plan = ref.watch(activePlanProvider);
    return workouts.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => Center(child: Text('读取历史失败：$error')),
      data: (items) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          _CalendarHeader(
            month: _month,
            onPrevious: () => setState(
              () => _month = DateTime(_month.year, _month.month - 1),
            ),
            onNext: () => setState(
              () => _month = DateTime(_month.year, _month.month + 1),
            ),
            onCurrentMonth: DateUtils.isSameMonth(_month, DateTime.now())
                ? null
                : () => setState(
                    () => _month = DateTime(
                      DateTime.now().year,
                      DateTime.now().month,
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          _MonthCalendar(
            month: _month,
            workouts: items,
            plan: plan.value,
            onDayTap: (date, workouts) => _openDay(context, date, workouts),
          ),
          const SizedBox(height: 14),
          const _Legend(),
          const SizedBox(height: 22),
          _RecentWorkouts(workouts: items),
        ],
      ),
    );
  }

  Future<void> _openDay(
    BuildContext context,
    DateTime date,
    List<WorkoutLog> workouts,
  ) async {
    WorkoutLog? selected;
    if (workouts.length > 1) {
      selected = await showModalBottomSheet<WorkoutLog>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(18),
                child: Text(
                  '选择要查看的训练',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              for (final workout in workouts)
                ListTile(
                  leading: Icon(
                    workoutDayStatus(workout) == WorkoutDayStatus.completed
                        ? Icons.check_circle_outline
                        : Icons.timelapse,
                  ),
                  title: Text(workout.title),
                  subtitle: Text(
                    workout.exercises
                        .map((exercise) => exercise.name)
                        .join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.pop(context, workout),
                ),
            ],
          ),
        ),
      );
      if (!context.mounted) return;
    } else if (workouts.isNotEmpty) {
      selected = workouts.single;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) =>
            JournalDetailPage(date: date, workoutId: selected?.id),
      ),
    );
  }
}

class _CalendarHeader extends StatelessWidget {
  const _CalendarHeader({
    required this.month,
    required this.onPrevious,
    required this.onNext,
    required this.onCurrentMonth,
  });

  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback? onCurrentMonth;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              onPressed: onPrevious,
              icon: const Icon(Icons.chevron_left, size: 30),
            ),
            Expanded(
              child: Text(
                DateFormat('yyyy年M月').format(month),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              onPressed: onNext,
              icon: const Icon(Icons.chevron_right, size: 30),
            ),
          ],
        ),
        if (onCurrentMonth != null)
          TextButton.icon(
            onPressed: onCurrentMonth,
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('回到本月'),
          ),
      ],
    );
  }
}

class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.month,
    required this.workouts,
    required this.plan,
    required this.onDayTap,
  });

  final DateTime month;
  final List<WorkoutLog> workouts;
  final TrainingPlan? plan;
  final void Function(DateTime date, List<WorkoutLog> workouts) onDayTap;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final leading = first.weekday - 1;
    final workoutsByDate = <String, List<WorkoutLog>>{};
    for (final workout in workouts) {
      workoutsByDate.putIfAbsent(_dateKey(workout.date), () => []).add(workout);
    }
    final sessions = {
      for (final session in plan?.sessions ?? const <PlanSession>[])
        _dateKey(session.date): session,
    };
    return Column(
      children: [
        Row(
          children: [
            for (final day in ['一', '二', '三', '四', '五', '六', '日'])
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      day,
                      style: const TextStyle(
                        color: AppColors.steel,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const Divider(height: 1),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: leading + days,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: 76,
          ),
          itemBuilder: (context, index) {
            if (index < leading) return const SizedBox.shrink();
            final day = index - leading + 1;
            final date = DateTime(month.year, month.month, day);
            final dayWorkouts =
                workoutsByDate[_dateKey(date)] ?? const <WorkoutLog>[];
            final workout = dayWorkouts.isEmpty
                ? null
                : dayWorkouts.firstWhere(
                    (item) => item.status == WorkoutStatus.completed,
                    orElse: () => dayWorkouts.last,
                  );
            final session = sessions[_dateKey(date)];
            final isToday = DateUtils.isSameDay(date, DateTime.now());
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onDayTap(date, dayWorkouts),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                child: Column(
                  children: [
                    Text(
                      '$day',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: isToday ? FontWeight.w900 : FontWeight.w500,
                        color: isToday ? AppColors.ember : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (workout != null || session != null)
                      _DayStatus(
                        workout: workout,
                        session: session,
                        date: date,
                        workoutCount: dayWorkouts.length,
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _DayStatus extends StatelessWidget {
  const _DayStatus({
    required this.workout,
    required this.session,
    required this.date,
    required this.workoutCount,
  });

  final WorkoutLog? workout;
  final PlanSession? session;
  final DateTime date;
  final int workoutCount;

  @override
  Widget build(BuildContext context) {
    final dayKey = '${date.year}-${date.month}-${date.day}';
    final status = workout == null ? null : workoutDayStatus(workout!);
    final completed = status == WorkoutDayStatus.completed;
    final inProgress = status == WorkoutDayStatus.inProgress;
    final notCompleted = status == WorkoutDayStatus.notCompleted;
    final volume = completed || inProgress ? workoutVolume(workout!) : null;
    final parts = workout != null
        ? BodyParts.forWorkout(workout!)
        : session == null
        ? const <String>[]
        : BodyParts.forPlanSession(session!);
    final missed =
        workout == null &&
        session != null &&
        date.isBefore(
          DateTime(
            DateTime.now().year,
            DateTime.now().month,
            DateTime.now().day,
          ),
        );

    return Expanded(
      child: Column(
        children: [
          if (completed || inProgress)
            Container(
              key: ValueKey('calendar-volume-$dayKey'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 1),
              decoration: BoxDecoration(
                color: inProgress
                    ? AppColors.loadingYellow
                    : AppColors.plateGreen,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                workoutCount > 1
                    ? '$workoutCount练'
                    : inProgress
                    ? '进行中'
                    : '${volume!.round()}',
                textAlign: TextAlign.center,
                maxLines: 1,
                style: const TextStyle(
                  color: AppColors.carbon,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
              ),
            )
          else if (notCompleted)
            const Text(
              '未完成',
              style: TextStyle(
                color: AppColors.steel,
                fontSize: 9,
                fontWeight: FontWeight.w700,
              ),
            )
          else if (missed)
            const Text(
              '未完成',
              style: TextStyle(
                color: AppColors.collarRed,
                fontSize: 9,
                fontWeight: FontWeight.w700,
              ),
            )
          else if (session != null)
            Text(
              '计划',
              style: TextStyle(
                color: AppColors.ember.withValues(alpha: 0.75),
                fontSize: 9,
                fontWeight: FontWeight.w700,
              ),
            ),
          if (completed || inProgress) const SizedBox(height: 1),
          for (final part in parts.take(2))
            Container(
              key: ValueKey('calendar-part-$dayKey-$part'),
              width: double.infinity,
              margin: const EdgeInsets.only(top: 1),
              padding: const EdgeInsets.symmetric(vertical: 1),
              decoration: BoxDecoration(
                color: completed || inProgress
                    ? AppColors.ink
                    : AppColors.steel.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                part,
                textAlign: TextAlign.center,
                maxLines: 1,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    return const Wrap(
      spacing: 14,
      runSpacing: 8,
      children: [
        _LegendItem(color: AppColors.plateGreen, label: '已完成容量'),
        _LegendItem(color: AppColors.loadingYellow, label: '进行中'),
        _LegendItem(color: AppColors.collarRed, label: '未完成'),
        _LegendItem(color: AppColors.steel, label: '计划部位'),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(color: AppColors.steel, fontSize: 12),
        ),
      ],
    );
  }
}

class _RecentWorkouts extends StatelessWidget {
  const _RecentWorkouts({required this.workouts});

  final List<WorkoutLog> workouts;

  @override
  Widget build(BuildContext context) {
    final completed =
        workouts
            .where((workout) => workout.status == WorkoutStatus.completed)
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '最近训练',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        if (completed.isEmpty)
          const Text('还没有完成的训练记录。', style: TextStyle(color: AppColors.steel))
        else
          for (final workout in completed.take(6))
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => JournalDetailPage(
                      date: workout.date,
                      workoutId: workout.id,
                    ),
                  ),
                ),
                title: Text(
                  '${DateFormat('M月d日').format(workout.date)} · '
                  '${workoutVolume(workout).round()} kg',
                ),
                subtitle: Text(
                  BodyParts.forWorkout(workout).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(
                  workout.feeling?.label ?? '',
                  style: const TextStyle(color: AppColors.ember),
                ),
              ),
            ),
      ],
    );
  }
}

String _dateKey(DateTime date) => '${date.year}-${date.month}-${date.day}';
