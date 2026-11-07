import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import 'training_plan.dart';

class PlanStartSelection {
  const PlanStartSelection({required this.startWeek, required this.startDate});

  final int startWeek;
  final DateTime startDate;
}

Future<PlanStartSelection?> showPlanSwitchSheet(
  BuildContext context, {
  required TrainingPlan plan,
  int initialWeek = 1,
}) {
  return showModalBottomSheet<PlanStartSelection>(
    context: context,
    isScrollControlled: true,
    builder: (context) =>
        _PlanSwitchSheet(plan: plan, initialWeek: initialWeek),
  );
}

class _PlanSwitchSheet extends StatefulWidget {
  const _PlanSwitchSheet({required this.plan, required this.initialWeek});

  final TrainingPlan plan;
  final int initialWeek;

  @override
  State<_PlanSwitchSheet> createState() => _PlanSwitchSheetState();
}

class _PlanSwitchSheetState extends State<_PlanSwitchSheet> {
  late int _startWeek = widget.initialWeek.clamp(1, widget.plan.weeks);
  late DateTime _startDate = widget.plan.startDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '开始执行计划',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.plan.name,
              style: const TextStyle(color: AppColors.steel),
            ),
            const SizedBox(height: 18),
            DropdownButtonFormField<int>(
              initialValue: _startWeek,
              decoration: const InputDecoration(labelText: '从第几周开始执行'),
              items: [
                for (var week = 1; week <= widget.plan.weeks; week++)
                  DropdownMenuItem(value: week, child: Text('第$week周')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _startWeek = value);
              },
            ),
            const SizedBox(height: 12),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              tileColor: AppColors.steel.withValues(alpha: 0.08),
              title: const Text('开始执行日期'),
              subtitle: Text(DateFormat('yyyy年M月d日').format(_startDate)),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: _pickDate,
            ),
            const SizedBox(height: 12),
            Card(
              color: AppColors.ember.withValues(alpha: 0.08),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  '将从第$_startWeek周开始，按所选日期重新安排后续训练。'
                  '之前的周次会标记为跳过；当前执行中的计划会暂停但不会删除。',
                  style: const TextStyle(height: 1.45),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(
                        context,
                        PlanStartSelection(
                          startWeek: _startWeek,
                          startDate: _startDate,
                        ),
                      );
                    },
                    child: const Text('开始执行'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (selected != null) {
      setState(() => _startDate = selected);
    }
  }
}
