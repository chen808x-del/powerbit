import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../ai/ai_guard.dart';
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
      children: [
        Text(
          '计划',
          style: theme.textTheme.headlineLarge?.copyWith(
            fontWeight: FontWeight.w900,
            letterSpacing: -1,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          pendingPlan != null
              ? '有一份已生成计划等待确认'
              : active.value == null
              ? '当前没有执行中的计划'
              : '正在执行的训练计划',
          style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.steel),
        ),
        const SizedBox(height: 28),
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
}

class _SavedPlanCard extends StatelessWidget {
  const _SavedPlanCard({required this.plan, required this.onSwitch});

  final TrainingPlan plan;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.fact_check_outlined,
                  color: AppColors.ember,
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
      ),
    );
  }
}

class _ActivePlanCard extends StatelessWidget {
  const _ActivePlanCard({
    required this.plan,
    required this.onView,
    required this.onNewPlan,
  });

  final TrainingPlan plan;
  final VoidCallback onView;
  final VoidCallback onNewPlan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = DateTime.now();
    final completedSessions = plan.sessions
        .where(
          (session) =>
              session.date.isBefore(
                DateTime(today.year, today.month, today.day),
              ) ||
              session.date.isAtSameMomentAs(
                DateTime(today.year, today.month, today.day),
              ),
        )
        .length;
    final progress = completedSessions / plan.sessions.length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.ember.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Text(
                    '执行中',
                    style: TextStyle(
                      color: AppColors.ember,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  '${plan.sessions.length}次训练',
                  style: const TextStyle(color: AppColors.steel),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              plan.name,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${plan.weeks}周 · ${plan.scheduleMode.label} · ${DateFormat('yyyy年M月d日').format(plan.startDate)}开始',
              style: const TextStyle(color: AppColors.steel),
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: progress.clamp(0, 1),
              minHeight: 7,
              borderRadius: BorderRadius.circular(99),
            ),
            const SizedBox(height: 18),
            FilledButton(onPressed: onView, child: const Text('查看完整计划')),
            const SizedBox(height: 8),
            TextButton(onPressed: onNewPlan, child: const Text('制定新计划')),
          ],
        ),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            const Icon(Icons.query_stats, size: 44, color: AppColors.ember),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.edit_note, color: AppColors.ember, size: 30),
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
              value: draft.deloadEvery == null
                  ? '不减载'
                  : '每${draft.deloadEvery}周',
            ),
            _SummaryRow(label: '模板', value: draft.templateName),
            _SummaryRow(
              label: '开始',
              value:
                  '${DateFormat('yyyy年M月d日').format(draft.startDate)} · ${draft.scheduleMode.label}',
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: onContinue, child: const Text('继续配置')),
            const SizedBox(height: 8),
            TextButton(onPressed: onDiscard, child: const Text('丢弃草稿')),
          ],
        ),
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
