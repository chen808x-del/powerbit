import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/design/load_system.dart';
import '../../core/theme/app_theme.dart';
import '../ai/ai_gateway.dart';
import '../ai/plan_generation_service.dart';
import '../journal/cycle_review.dart';
import '../journal/cycle_review_policy.dart';
import '../journal/cycle_review_repository.dart';
import '../workout/workout_log.dart';
import '../workout/workout_repository.dart';
import 'plan_day_editor_page.dart';
import 'plan_models.dart';
import 'plan_repository.dart';
import 'training_plan.dart';

class PlanPreviewPage extends ConsumerStatefulWidget {
  const PlanPreviewPage({super.key});

  @override
  ConsumerState<PlanPreviewPage> createState() => _PlanPreviewPageState();
}

class _PlanPreviewPageState extends ConsumerState<PlanPreviewPage> {
  bool _reviewBusy = false;

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(activePlanProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('计划预览'),
        actions: [
          active.whenOrNull(
                data: (plan) => plan == null
                    ? null
                    : IconButton(
                        tooltip: '修改日程',
                        onPressed: () => _editSchedule(plan),
                        icon: const Icon(Icons.edit_calendar_outlined),
                      ),
              ) ??
              const SizedBox.shrink(),
        ],
      ),
      body: active.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(child: Text('读取计划失败：$error')),
        data: (plan) {
          if (plan == null) {
            return const Center(child: Text('当前没有训练计划'));
          }
          final workouts =
              ref.watch(workoutLogsProvider).value ?? const <WorkoutLog>[];
          final planWorkouts = workouts
              .where(
                (workout) =>
                    workout.planId == plan.id &&
                    workout.status == WorkoutStatus.completed,
              )
              .toList();
          final canReview = canGenerateCycleReview(
            plan: plan,
            workouts: planWorkouts,
            now: DateTime.now(),
          );
          final review = ref.watch(cycleReviewProvider(plan.id)).value;
          return Stack(
            children: [
              _PlanBody(
                plan: plan,
                onOpenSession: (session) => _openSession(plan, session),
                onMissed: (session) => _handleMissed(plan, session),
                onNewPlan: () => _newPlan(plan),
                review: review,
                canReview: canReview,
                onReview: () => _review(plan, planWorkouts, review),
              ),
              if (_reviewBusy)
                const ColoredBox(
                  color: Color(0x55000000),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openSession(TrainingPlan plan, PlanSession session) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) =>
            PlanDayEditorPage(plan: plan, sessionId: session.id),
      ),
    );
    if (changed == true) {
      ref.invalidate(activePlanProvider);
    }
  }

  Future<void> _handleMissed(TrainingPlan plan, PlanSession session) async {
    final action = await showDialog<MissedSessionAction>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('错过这次训练'),
        content: const Text('选择如何处理这次未执行的训练。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, MissedSessionAction.makeup),
            child: const Text('之后补做'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, MissedSessionAction.shift),
            child: const Text('顺延'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, MissedSessionAction.skip),
            child: const Text('跳过'),
          ),
        ],
      ),
    );
    if (action == null) return;
    final updated = ref
        .read(planRepositoryProvider)
        .applyMissedAction(plan, session.id, action);
    await ref.read(planRepositoryProvider).updatePlan(updated);
    ref.invalidate(activePlanProvider);
  }

  Future<void> _editSchedule(TrainingPlan plan) async {
    var selectedDate = plan.startDate;
    var selectedMode = plan.scheduleMode;
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.viewInsetsOf(context).bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '修改日程',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 18),
                SegmentedButton<PlanScheduleMode>(
                  segments: const [
                    ButtonSegment(
                      value: PlanScheduleMode.weekdays,
                      label: Text('星期模式'),
                    ),
                    ButtonSegment(
                      value: PlanScheduleMode.interval,
                      label: Text('无视星期'),
                    ),
                  ],
                  selected: {selectedMode},
                  onSelectionChanged: (value) {
                    setSheetState(() => selectedMode = value.first);
                  },
                ),
                const SizedBox(height: 12),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  tileColor: AppColors.steel.withValues(alpha: 0.08),
                  title: const Text('开始日期'),
                  subtitle: Text(DateFormat('yyyy年M月d日').format(selectedDate)),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: () async {
                    final selected = await showDatePicker(
                      context: context,
                      initialDate: selectedDate,
                      firstDate: DateTime.now().subtract(
                        const Duration(days: 365),
                      ),
                      lastDate: DateTime.now().add(const Duration(days: 730)),
                    );
                    if (selected != null) {
                      setSheetState(() => selectedDate = selected);
                    }
                  },
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('保存日程'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (result != true) return;
    final updated = ref
        .read(planRepositoryProvider)
        .reschedule(plan, startDate: selectedDate, mode: selectedMode);
    await ref.read(planRepositoryProvider).updatePlan(updated);
    ref.invalidate(activePlanProvider);
  }

  Future<void> _newPlan(TrainingPlan plan) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('制定新计划？'),
        content: Text('新计划确认后会替换“${plan.name}”，历史训练日志保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('继续'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      context.push('/plan/setup');
    }
  }

  Future<void> _review(
    TrainingPlan plan,
    List<WorkoutLog> workouts,
    CycleReview? existing,
  ) async {
    if (existing != null) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('复盘总结'),
          content: SingleChildScrollView(child: Text(existing.summary)),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      return;
    }
    setState(() => _reviewBusy = true);
    try {
      final summaries = [
        for (final workout in workouts)
          {
            'date': workout.date.toIso8601String(),
            'feeling': workout.feeling?.name,
            'comment': workout.comment,
            'exercises': workout.toJson()['exercises'],
          },
      ];
      final summary = await ref
          .read(planGenerationServiceProvider)
          .reviewCycle(plan: plan, workoutSummaries: summaries);
      final review = CycleReview(
        planId: plan.id,
        summary: summary,
        generatedAt: DateTime.now().toUtc(),
      );
      await ref.read(cycleReviewRepositoryProvider).save(review);
      ref.invalidate(cycleReviewProvider(plan.id));
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('复盘总结'),
            content: SingleChildScrollView(child: Text(summary)),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('知道了'),
              ),
            ],
          ),
        );
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '复盘生成失败：${error is AiRequestException ? error.message : error}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _reviewBusy = false);
    }
  }
}

class _PlanBody extends StatefulWidget {
  const _PlanBody({
    required this.plan,
    required this.onOpenSession,
    required this.onMissed,
    required this.onNewPlan,
    required this.review,
    required this.canReview,
    required this.onReview,
  });

  final TrainingPlan plan;
  final ValueChanged<PlanSession> onOpenSession;
  final ValueChanged<PlanSession> onMissed;
  final VoidCallback onNewPlan;
  final CycleReview? review;
  final bool canReview;
  final VoidCallback onReview;

  @override
  State<_PlanBody> createState() => _PlanBodyState();
}

class _PlanBodyState extends State<_PlanBody> {
  final Set<int> _expandedWeeks = {};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = dateOnly(DateTime.now());
    final weeks =
        widget.plan.sessions.map((session) => session.week).toSet().toList()
          ..sort();
    final reached = widget.plan.sessions
        .where(
          (session) =>
              session.date.isBefore(today) ||
              session.date.isAtSameMomentAs(today),
        )
        .length;
    final progress = widget.plan.sessions.isEmpty
        ? 0.0
        : reached / widget.plan.sessions.length;
    return ListView(
      padding: appPagePadding(context, top: 16),
      children: [
        SleeveSurface(
          color: AppColors.carbon,
          accent: AppColors.plateBlue,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const PlateDot(color: AppColors.loadingYellow),
                  const SizedBox(width: 8),
                  Text(
                    '${widget.plan.scheduleMode.label} · '
                    '${widget.plan.trainingDaysPerWeek}练/周',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                widget.plan.name,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${widget.plan.weeks}周 · ${widget.plan.sessions.length}次训练',
                style: AppType.data.copyWith(color: Colors.white70),
              ),
              if (widget.plan.cycleSummary.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  widget.plan.cycleSummary,
                  style: const TextStyle(color: Colors.white70, height: 1.5),
                ),
              ],
              const SizedBox(height: 16),
              LoadTrack(
                value: progress,
                color: AppColors.plateGreen,
                trackColor: AppColors.darkSurfaceMuted,
                segments: 12,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        for (final week in weeks)
          _WeekSection(
            week: week,
            sessions: widget.plan.sessions
                .where((session) => session.week == week)
                .toList(),
            today: today,
            expanded: _expandedWeeks.contains(week),
            onExpansionChanged: (expanded) {
              setState(() {
                if (expanded) {
                  _expandedWeeks.add(week);
                } else {
                  _expandedWeeks.remove(week);
                }
              });
            },
            onOpenSession: widget.onOpenSession,
            onMissed: widget.onMissed,
          ),
        const SizedBox(height: 10),
        SleeveSurface(
          accent: widget.canReview
              ? AppColors.plateGreen
              : AppColors.loadingYellow,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '周期复盘',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                widget.canReview ? '根据已完成训练生成总结和后续建议。' : '计划执行满一周且存在训练记录后解锁。',
                style: const TextStyle(color: AppColors.steel),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: widget.canReview ? widget.onReview : null,
                child: Text(widget.review == null ? '生成复盘总结' : '查看复盘总结'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: widget.onNewPlan, child: const Text('制定新计划')),
      ],
    );
  }
}

class _WeekSection extends StatelessWidget {
  const _WeekSection({
    required this.week,
    required this.sessions,
    required this.today,
    required this.expanded,
    required this.onExpansionChanged,
    required this.onOpenSession,
    required this.onMissed,
  });

  final int week;
  final List<PlanSession> sessions;
  final DateTime today;
  final bool expanded;
  final ValueChanged<bool> onExpansionChanged;
  final ValueChanged<PlanSession> onOpenSession;
  final ValueChanged<PlanSession> onMissed;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: ValueKey('plan-preview-week-$week'),
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        initiallyExpanded: expanded,
        maintainState: true,
        onExpansionChanged: onExpansionChanged,
        title: Text(
          '第$week周${sessions.first.isDeload ? ' · 减载' : ''}',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        children: [
          for (final session in sessions)
            _SessionTile(
              session: session,
              today: today,
              onOpen: () => onOpenSession(session),
              onMissed: () => onMissed(session),
            ),
        ],
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.session,
    required this.today,
    required this.onOpen,
    required this.onMissed,
  });

  final PlanSession session;
  final DateTime today;
  final VoidCallback onOpen;
  final VoidCallback onMissed;

  @override
  Widget build(BuildContext context) {
    final locked = !session.date.isAfter(today);
    final missed =
        session.date.isBefore(today) &&
        !session.isSkipped &&
        !session.isMakeupPending;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.steel.withValues(alpha: 0.18)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            ListTile(
              onTap: onOpen,
              title: Text(
                DateFormat('M月d日 EEEE').format(session.date),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                session.isSkipped
                    ? '已跳过'
                    : session.isMakeupPending
                    ? '待补做'
                    : session.exercises
                          .map((exercise) => exercise.name)
                          .join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Icon(locked ? Icons.lock_outline : Icons.edit_outlined),
            ),
            if (missed)
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 14, bottom: 8),
                  child: TextButton(
                    onPressed: onMissed,
                    child: const Text('处理错过训练'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
