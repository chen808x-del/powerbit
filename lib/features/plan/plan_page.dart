import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/design/load_system.dart';
import '../../core/theme/app_theme.dart';
import '../ai/ai_guard.dart';
import '../ai/clarification_dialogs.dart';
import '../ai/clarification_repository.dart';
import '../ai/plan_revision_job.dart';
import '../workout/workout_day_status.dart';
import '../workout/workout_log.dart';
import '../workout/workout_repository.dart';
import 'plan_models.dart';
import 'plan_repository.dart';
import 'plan_switch_sheet.dart';
import 'training_plan.dart';

class PlanPage extends ConsumerWidget {
  const PlanPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final draft = ref.watch(planDraftProvider);
    final active = ref.watch(activePlanProvider);
    final candidate = ref.watch(candidatePlanProvider);
    final plans = ref.watch(trainingPlansProvider);
    final pendingPlan = candidate.value;
    final revisionJob = ref.watch(planRevisionJobProvider);
    return ListView(
      padding: appPagePadding(context, top: 22, bottom: 28),
      children: [
        Text(
          pendingPlan != null
              ? '有一份已生成计划等待确认'
              : active.value == null
              ? '当前没有执行中的计划'
              : '正在执行的训练计划',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 20),
        if (revisionJob.status != PlanRevisionJobStatus.idle) ...[
          _BackgroundRevisionCard(
            job: revisionJob,
            pendingPlan: pendingPlan,
            onView: () =>
                _viewBackgroundRevision(context, ref, pendingPlan, revisionJob),
            onDismiss: () => ref.read(planRevisionJobProvider.notifier).clear(),
          ),
          const SizedBox(height: 16),
        ],
        if (pendingPlan != null) ...[
          _CandidatePlanCard(
            plan: pendingPlan,
            onContinue: () => context.push('/plan/generated'),
          ),
          const SizedBox(height: 16),
        ],
        active.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text('读取计划草稿失败：$error'),
            ),
          ),
          data: (plan) => plan == null
              ? pendingPlan != null
                    ? const SizedBox.shrink()
                    : draft.when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (error, stackTrace) => Text('读取草稿失败：$error'),
                        data: (value) => value == null
                            ? _NewPlanCard(
                                onStart: () => _openPlanSetup(context, ref),
                              )
                            : _DraftCard(
                                draft: value,
                                onContinue: () => _openPlanSetup(context, ref),
                                onDiscard: () => _discardDraft(context, ref),
                              ),
                      )
              : Column(
                  children: [
                    _ActivePlanCard(
                      plan: plan,
                      onView: () => context.push('/plan/preview'),
                      onNewPlan: () => _openPlanSetup(context, ref),
                    ),
                    if (pendingPlan == null && draft.value != null) ...[
                      const SizedBox(height: 16),
                      _DraftCard(
                        draft: draft.value!,
                        onContinue: () => _openPlanSetup(context, ref),
                        onDiscard: () => _discardDraft(context, ref),
                      ),
                    ],
                  ],
                ),
        ),
        if (plans.value?.any(
              (plan) => plan.status != TrainingPlanStatus.active,
            ) ==
            true) ...[
          const SizedBox(height: 24),
          Text(
            '计划库',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          for (final plan in plans.value!.where(
            (plan) => plan.status != TrainingPlanStatus.active,
          ))
            _SavedPlanCard(
              plan: plan,
              onSwitch: () => _switchPlan(context, ref, plan),
            ),
        ],
      ],
    );
  }

  Future<void> _discardDraft(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('丢弃计划草稿？'),
        content: const Text('已经填写的计划内容将被删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('丢弃'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(planDraftProvider.notifier).discard();
    }
  }

  static Future<void> renamePlan(
    BuildContext context,
    WidgetRef ref,
    TrainingPlan plan,
  ) async {
    final next = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _PlanRenameDialog(initialName: plan.name),
    );
    if (next == null || !context.mounted) return;
    if (next.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('计划名称不能为空')));
      return;
    }
    final renamed = await ref
        .read(planRepositoryProvider)
        .renamePlan(plan, next);
    if (!context.mounted) return;
    if (!renamed) return;
    ref.invalidate(activePlanProvider);
    ref.invalidate(trainingPlansProvider);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已改名为“${next.trim()}”')));
  }

  Future<void> _openPlanSetup(BuildContext context, WidgetRef ref) async {
    if (await ensureAiConfigured(context, ref) && context.mounted) {
      context.push('/plan/setup');
    }
  }

  Future<void> _switchPlan(
    BuildContext context,
    WidgetRef ref,
    TrainingPlan plan,
  ) async {
    final selection = await showPlanSwitchSheet(context, plan: plan);
    if (selection == null || !context.mounted) return;
    try {
      await ref
          .read(planRepositoryProvider)
          .activatePlanAt(
            plan,
            startWeek: selection.startWeek,
            startDate: selection.startDate,
          );
      ref.invalidate(activePlanProvider);
      ref.invalidate(trainingPlansProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已切换到“${plan.name}”')));
      }
    } on Object catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('切换失败：$error')));
      }
    }
  }

  Future<void> _viewBackgroundRevision(
    BuildContext context,
    WidgetRef ref,
    TrainingPlan? pendingPlan,
    PlanRevisionJobState job,
  ) async {
    final revised = job.afterPlan;
    final summary = job.summary;
    if (pendingPlan == null ||
        revised == null ||
        summary == null ||
        job.candidatePlanId != pendingPlan.id) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('该后台修改结果已失效，请重新发起 AI 修改')));
      return;
    }
    final apply = await showPlanRevisionDiffDialog(
      context,
      before: pendingPlan,
      after: revised,
      summary: summary,
    );
    if (!context.mounted || !apply) return;
    ref.read(planRepositoryProvider).saveCandidate(revised);
    ref
        .read(clarificationRepositoryProvider)
        .clear(ClarificationRepository.planRevisionDraftId);
    ref.read(planRevisionJobProvider.notifier).clear();
    ref.invalidate(candidatePlanProvider);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('计划修改已应用，请复核后确认使用')));
  }
}

class _BackgroundRevisionCard extends StatelessWidget {
  const _BackgroundRevisionCard({
    required this.job,
    required this.pendingPlan,
    required this.onView,
    required this.onDismiss,
  });

  final PlanRevisionJobState job;
  final TrainingPlan? pendingPlan;
  final VoidCallback onView;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final completed = job.isCompleted;
    final failed = job.isFailed;
    final accent = completed
        ? AppColors.plateGreen
        : failed
        ? AppColors.collarRed
        : AppColors.loadingYellow;
    return SleeveSurface(
      accent: accent,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LoadPill(
            label: completed
                ? '后台修改已完成'
                : failed
                ? '后台修改失败'
                : 'AI 正在后台修改',
            color: accent,
          ),
          const SizedBox(height: 12),
          Text(
            job.summary?.goal.isNotEmpty == true
                ? job.summary!.goal
                : job.request,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (job.isRunning) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
            const SizedBox(height: 6),
            const Text(
              '你可以继续查看其他页面，完成后会收到提示。',
              style: TextStyle(color: AppColors.steel, fontSize: 12),
            ),
          ],
          if (failed) ...[
            const SizedBox(height: 8),
            Text(
              job.error ?? '原计划保持不变',
              style: const TextStyle(color: AppColors.collarRed),
            ),
          ],
          if (completed) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: pendingPlan == null ? null : onView,
              child: const Text('查看修改'),
            ),
          ],
          if (!job.isRunning) ...[
            const SizedBox(height: 4),
            TextButton(onPressed: onDismiss, child: const Text('关闭提示')),
          ],
        ],
      ),
    );
  }
}

class _SavedPlanCard extends StatelessWidget {
  const _SavedPlanCard({required this.plan, required this.onSwitch});

  final TrainingPlan plan;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SleeveSurface(
        accent: switch (plan.status) {
          TrainingPlanStatus.paused => AppColors.loadingYellow,
          TrainingPlanStatus.completed => AppColors.plateGreen,
          TrainingPlanStatus.replaced => AppColors.steel,
          _ => AppColors.plateBlue,
        },
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    plan.name,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Chip(label: Text(_statusLabel(plan.status))),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${plan.weeks}周 · ${plan.sessions.length}次训练'
              ' · 原开始日期 ${DateFormat('yyyy年M月d日').format(plan.startDate)}',
              style: const TextStyle(color: AppColors.steel),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onSwitch, child: const Text('切换到此计划')),
          ],
        ),
      ),
    );
  }

  String _statusLabel(TrainingPlanStatus status) {
    return switch (status) {
      TrainingPlanStatus.pending => '待确认',
      TrainingPlanStatus.active => '执行中',
      TrainingPlanStatus.paused => '已暂停',
      TrainingPlanStatus.completed => '已完成',
      TrainingPlanStatus.replaced => '历史计划',
    };
  }
}

class _CandidatePlanCard extends StatelessWidget {
  const _CandidatePlanCard({required this.plan, required this.onContinue});

  final TrainingPlan plan;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SleeveSurface(
      accent: AppColors.loadingYellow,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.fact_check_outlined,
                color: AppColors.plateBlue,
                size: 30,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '计划已生成，等待确认',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            plan.name,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${plan.weeks}周 · ${plan.sessions.length}次训练'
            '${plan.scheduleMode.label.isEmpty ? '' : ' · ${plan.scheduleMode.label}'}',
            style: const TextStyle(color: AppColors.steel),
          ),
          const SizedBox(height: 18),
          FilledButton(onPressed: onContinue, child: const Text('继续确认计划')),
        ],
      ),
    );
  }
}

/// Rename dialog that owns its controller, so the text field keeps working
/// while the dialog's closing animation runs.
class _PlanRenameDialog extends StatefulWidget {
  const _PlanRenameDialog({required this.initialName});

  final String initialName;

  @override
  State<_PlanRenameDialog> createState() => _PlanRenameDialogState();
}

class _PlanRenameDialogState extends State<_PlanRenameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('修改计划名称'),
      content: TextField(
        key: const ValueKey('plan-rename-field'),
        controller: _controller,
        autofocus: true,
        maxLength: 40,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: const InputDecoration(hintText: '输入新的计划名称'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const ValueKey('plan-rename-confirm'),
          onPressed: _submit,
          child: const Text('保存'),
        ),
      ],
    );
  }
}

class _ActivePlanCard extends ConsumerWidget {
  const _ActivePlanCard({
    required this.plan,
    required this.onView,
    required this.onNewPlan,
  });

  final TrainingPlan plan;
  final VoidCallback onView;
  final VoidCallback onNewPlan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final workouts =
        ref.watch(workoutLogsProvider).value ?? const <WorkoutLog>[];
    final finishedSessionIds = {
      for (final workout in workouts)
        if (isFinishedWorkout(workout)) workout.sessionId,
    };
    final finishedSessions = plan.sessions
        .where((session) => finishedSessionIds.contains(session.id))
        .length;
    return SleeveSurface(
      color: AppColors.carbon,
      accent: AppColors.plateBlue,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const LoadPill(label: '执行中', color: AppColors.loadingYellow),
              const Spacer(),
              Text(
                '${plan.sessions.length} 次训练',
                style: AppType.data.copyWith(color: Colors.white70),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  plan.name,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                key: const ValueKey('plan-rename-button'),
                tooltip: '修改计划名称',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 36,
                  height: 36,
                ),
                iconSize: 20,
                color: Colors.white70,
                onPressed: () => PlanPage.renamePlan(context, ref, plan),
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${plan.weeks}周 · ${plan.scheduleMode.label} · ${DateFormat('yyyy年M月d日').format(plan.startDate)}开始',
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 18),
          PlanProgressBar(
            completed: finishedSessions,
            total: plan.sessions.length,
            color: AppColors.plateBlue,
            trackColor: AppColors.darkSurfaceMuted,
            labelColor: Colors.white70,
          ),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.carbon,
            ),
            onPressed: onView,
            child: const Text('查看完整计划'),
          ),
          const SizedBox(height: 6),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white70),
            onPressed: onNewPlan,
            child: const Text('制定新计划'),
          ),
        ],
      ),
    );
  }
}

class _NewPlanCard extends StatelessWidget {
  const _NewPlanCard({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SleeveSurface(
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.plateBlue.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.query_stats,
              size: 32,
              color: AppColors.plateBlue,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '创建你的周期计划',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '任务、背景、模板、AI 教练原则和计划格式将逐步配置。',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.steel,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(onPressed: onStart, child: const Text('制定计划')),
        ],
      ),
    );
  }
}

class _DraftCard extends StatelessWidget {
  const _DraftCard({
    required this.draft,
    required this.onContinue,
    required this.onDiscard,
  });

  final PlanDraft draft;
  final VoidCallback onContinue;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SleeveSurface(
      accent: AppColors.loadingYellow,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.edit_note, color: AppColors.plateBlue, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '计划草稿已保存',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SummaryRow(label: '周期', value: draft.cycles.join('、')),
          _SummaryRow(label: '长度', value: '${draft.weeks}周'),
          _SummaryRow(
            label: '减载',
            value: draft.deloadEvery == null ? '不减载' : '每${draft.deloadEvery}周',
          ),
          _SummaryRow(label: '模板', value: draft.templateName),
          _SummaryRow(
            label: '开始',
            value:
                '${DateFormat('yyyy年M月d日').format(draft.startDate)} · ${draft.scheduleMode.label}',
          ),
          const SizedBox(height: 20),
          FilledButton(onPressed: onContinue, child: const Text('继续配置')),
          const SizedBox(height: 6),
          TextButton(onPressed: onDiscard, child: const Text('丢弃草稿')),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 52,
            child: Text(label, style: const TextStyle(color: AppColors.steel)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
