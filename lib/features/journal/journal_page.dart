import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../plan/plan_repository.dart';
import '../plan/training_plan.dart';
import '../workout/workout_log.dart';
import '../workout/workout_repository.dart';
import 'journal_detail_page.dart';
import 'training_stats_view.dart';

class JournalPage extends StatelessWidget {
  const JournalPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '训练日志',
                style: Theme.of(context).textTheme.headlineLarge
                    ?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -1),
              ),
            ),
          ),
          const TabBar(
            tabs: [
              Tab(text: '历史'),
              Tab(text: '统计'),
            ],
          ),
          const Expanded(
            child: TabBarView(children: [HistoryView(), TrainingStatsView()]),
          ),
        ],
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
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          _CalendarHeader(
            month: _month,
            onPrevious: () => setState(
              () => _month = DateTime(_month.year, _month.month - 1),
            ),
            onNext: () => setState(
              () => _month = DateTime(_month.year, _month.month + 1),
            ),
          ),
          const SizedBox(height: 10),
          _MonthCalendar(
            month: _month,
            workouts: items,
            plan: plan.value,
            onDayTap: (date, workout) {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) =>
                      JournalDetailPage(date: date, workoutId: workout?.id),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          const _Legend(),
          const SizedBox(height: 20),
          _RecentWorkouts(workouts: items),
        ],
      ),
    );
  }
}

class _CalendarHeader extends StatelessWidget {
  const _CalendarHeader({
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(onPressed: onPrevious, icon: const Icon(Icons.chevron_left)),
        Expanded(
          child: Text(
            DateFormat('yyyy年M月').format(month),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
        ),
        IconButton(onPressed: onNext, icon: const Icon(Icons.chevron_right)),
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
  final void Function(DateTime date, WorkoutLog? workout) onDayTap;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final leading = first.weekday - 1;
    final workoutByDate = {
      for (final workout in workouts) _dateKey(workout.date): workout,
    };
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
                  child: Text(
                    day,
                    style: const TextStyle(
                      color: AppColors.steel,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: leading + days,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: 54,
          ),
          itemBuilder: (context, index) {
            if (index < leading) return const SizedBox.shrink();
            final day = index - leading + 1;
            final date = DateTime(month.year, month.month, day);
            final workout = workoutByDate[_dateKey(date)];
            final session = sessions[_dateKey(date)];
            final isToday = DateUtils.isSameDay(date, DateTime.now());
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: workout == null && session == null
                  ? null
                  : () => onDayTap(date, workout),
              child: Container(
                margin: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: isToday
                      ? Border.all(color: AppColors.ember, width: 1.5)
                      : null,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$day',
                      style: TextStyle(
                        fontWeight: isToday ? FontWeight.w900 : FontWeight.w500,
                      ),
                    ),
                    if (workout != null || session != null)
                      Container(
                        width: 7,
                        height: 7,
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(
                          color: _stateColor(workout, session, date),
                          shape: BoxShape.circle,
                        ),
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

  Color _stateColor(WorkoutLog? workout, PlanSession? session, DateTime date) {
    if (workout?.status == WorkoutStatus.completed) return Colors.green;
    if (workout?.status == WorkoutStatus.inProgress) return Colors.orange;
    if (session?.isSkipped == true) return AppColors.steel;
    if (session != null && date.isBefore(dateOnly(DateTime.now()))) {
      return Colors.red;
    }
    return AppColors.ember;
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    return const Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        _LegendItem(color: Colors.green, label: '已完成'),
        _LegendItem(color: Colors.orange, label: '进行中'),
        _LegendItem(color: Colors.red, label: '未完成'),
        _LegendItem(color: AppColors.ember, label: '计划日'),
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
        Text(label, style: const TextStyle(color: AppColors.steel)),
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
                title: Text(DateFormat('M月d日 · EEEE').format(workout.date)),
                subtitle: Text(
                  workout.exercises
                      .where((exercise) => exercise.planned)
                      .map((exercise) => exercise.name)
                      .join(' · '),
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

DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);
