import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/design/load_system.dart';
import '../../core/theme/app_theme.dart';
import '../ai/ai_gateway.dart';
import '../ai/plan_generation_service.dart';
import '../backup/backup_service.dart';
import 'plan_day_editor_page.dart';
import 'plan_repository.dart';
import 'plan_switch_sheet.dart';
import 'training_plan.dart';

class GeneratedPlanPage extends ConsumerStatefulWidget {
  const GeneratedPlanPage({super.key});

  @override
  ConsumerState<GeneratedPlanPage> createState() => _GeneratedPlanPageState();
}

class _GeneratedPlanPageState extends ConsumerState<GeneratedPlanPage> {
  bool _busy = false;
  final Set<int> _expandedWeeks = {1};

  @override
  Widget build(BuildContext context) {
    final candidate = ref.watch(candidatePlanProvider);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: '退出并保留草稿',
          onPressed: () => context.go('/plan'),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('确认训练计划'),
      ),
      body: candidate.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(child: Text('读取计划失败：$error')),
        data: (plan) => plan == null
            ? const Center(child: Text('没有待确认的计划'))
            : Stack(
                children: [
                  _PlanReview(
                    plan: plan,
                    onActivate: _activate,
                    onAiEdit: _aiEdit,
                    onManualEdit: _manualEdit,
                    expandedWeeks: _expandedWeeks,
                    onWeekExpansionChanged: (week, expanded) {
                      setState(() {
                        if (expanded) {
                          _expandedWeeks.add(week);
                        } else {
                          _expandedWeeks.remove(week);
                        }
                      });
                    },
                  ),
                  if (_busy)
                    const ColoredBox(
                      color: Color(0x66000000),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                ],
              ),
      ),
    );
  }

  Future<void> _activate(TrainingPlan plan) async {
    final selection = await showPlanSwitchSheet(context, plan: plan);
    if (selection == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(backupServiceProvider).createRecoveryPoint();
      await ref
          .read(planRepositoryProvider)
          .activatePlanAt(
            plan,
            startWeek: selection.startWeek,
            startDate: selection.startDate,
            consumeCandidate: true,
          );
      ref.read(planRepositoryProvider).deleteDraft();
      ref.invalidate(activePlanProvider);
      ref.invalidate(trainingPlansProvider);
      ref.invalidate(candidatePlanProvider);
      ref.invalidate(planDraftProvider);
      if (mounted) context.go('/plan');
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('计划启用失败：$error')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _aiEdit(TrainingPlan plan) async {
    final controller = TextEditingController();
    final request = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('让 AI 修改计划'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          autofocus: true,
          decoration: const InputDecoration(hintText: '例如：把第二周深蹲强度降低，增加卧推辅助量'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('提交修改'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (request == null || request.isEmpty || !mounted) return;

    setState(() => _busy = true);
    try {
      final draft = await ref.read(planDraftProvider.future);
      if (draft == null) {
        throw const AiRequestException('计划配置草稿不存在');
      }
      final revised = await ref
          .read(planGenerationServiceProvider)
          .revisePlan(plan: plan, draft: draft, request: request);
      ref.read(planRepositoryProvider).saveCandidate(revised);
      ref.invalidate(candidatePlanProvider);
      if (mounted) {
        await _showDiff(plan, revised);
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('修改失败：$error')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _manualEdit(TrainingPlan plan) async {
    final session = await showModalBottomSheet<PlanSession>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          shrinkWrap: true,
          children: [
            const Text(
              '选择要修改的训练日',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            for (final item in plan.sessions)
              ListTile(
                title: Text(
                  '第${item.week}周 · ${DateFormat('M月d日').format(item.date)}',
                ),
                subtitle: Text(
                  item.exercises.map((exercise) => exercise.name).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => Navigator.pop(context, item),
              ),
          ],
        ),
      ),
    );
    if (session == null || !mounted) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => PlanDayEditorPage(
          plan: plan,
          sessionId: session.id,
          candidate: true,
        ),
      ),
    );
    if (changed == true) {
      ref.invalidate(candidatePlanProvider);
    }
  }

  Future<void> _showDiff(TrainingPlan before, TrainingPlan after) async {
    final changedSessions = <String>[];
    for (var index = 0; index < after.sessions.length; index++) {
      if (index >= before.sessions.length ||
          before.sessions[index].toJson().toString() !=
              after.sessions[index].toJson().toString()) {
        changedSessions.add(
          '第${after.sessions[index].week}周 · '
          '${DateFormat('M月d日').format(after.sessions[index].date)}',
        );
      }
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('AI 修改已完成'),
        content: Text(
          changedSessions.isEmpty
              ? '计划名称或周期说明有所调整，请检查完整计划。'
              : '以下训练日有变化：\n${changedSessions.join('\n')}\n\n请复核完整计划后再确认使用。',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }
}

class _PlanReview extends StatelessWidget {
  const _PlanReview({
    required this.plan,
    required this.onActivate,
    required this.onAiEdit,
    required this.onManualEdit,
    required this.expandedWeeks,
    required this.onWeekExpansionChanged,
  });

  final TrainingPlan plan;
  final ValueChanged<TrainingPlan> onActivate;
  final ValueChanged<TrainingPlan> onAiEdit;
  final ValueChanged<TrainingPlan> onManualEdit;
  final Set<int> expandedWeeks;
  final void Function(int week, bool expanded) onWeekExpansionChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: appPagePadding(context, top: 16),
      children: [
        SleeveSurface(
          color: AppColors.carbon,
          accent: AppColors.loadingYellow,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  PlateDot(color: AppColors.loadingYellow),
                  SizedBox(width: 8),
                  Text(
                    '等待确认',
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                plan.name,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${plan.weeks}周 · 每周${plan.trainingDaysPerWeek}练 · ${plan.sessions.length}次训练',
                style: AppType.data.copyWith(color: Colors.white70),
              ),
              if (plan.cycleSummary.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  plan.cycleSummary,
                  style: const TextStyle(color: Colors.white70, height: 1.5),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        for (final week in plan.sessions.map((item) => item.week).toSet())
          _WeekPlan(
            week: week,
            sessions: plan.sessions
                .where((session) => session.week == week)
                .toList(),
            expanded: expandedWeeks.contains(week),
            onExpansionChanged: (expanded) {
              onWeekExpansionChanged(week, expanded);
            },
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => onActivate(plan),
          child: const Text('确认使用此计划'),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => onManualEdit(plan),
                child: const Text('手动修改'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                onPressed: () => onAiEdit(plan),
                child: const Text('AI 修改'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _WeekPlan extends StatelessWidget {
  const _WeekPlan({
    required this.week,
    required this.sessions,
    required this.expanded,
    required this.onExpansionChanged,
  });

  final int week;
  final List<PlanSession> sessions;
  final bool expanded;
  final ValueChanged<bool> onExpansionChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        initiallyExpanded: expanded,
        maintainState: true,
        onExpansionChanged: onExpansionChanged,
        title: Text(
          '第$week周${sessions.first.isDeload ? ' · 减载' : ''}',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text('${sessions.length}次训练'),
        children: [
          for (final session in sessions)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        DateFormat('M月d日 EEEE').format(session.date),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      if (session.phase.isNotEmpty)
                        Text(
                          session.phase,
                          style: const TextStyle(color: AppColors.steel),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columnSpacing: 22,
                      columns: const [
                        DataColumn(label: Text('动作')),
                        DataColumn(label: Text('组')),
                        DataColumn(label: Text('kg')),
                        DataColumn(label: Text('次数')),
                        DataColumn(label: Text('RPE')),
                      ],
                      rows: [
                        for (final exercise in session.exercises)
                          for (
                            var index = 0;
                            index < exercise.sets.length;
                            index++
                          )
                            DataRow(
                              cells: [
                                DataCell(
                                  Text(
                                    index == 0 ? exercise.name : '',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                DataCell(Text('${index + 1}')),
                                DataCell(
                                  Text(_format(exercise.sets[index].weightKg)),
                                ),
                                DataCell(Text('${exercise.sets[index].reps}')),
                                DataCell(
                                  Text(_format(exercise.sets[index].rpe)),
                                ),
                              ],
                            ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _format(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';
}
