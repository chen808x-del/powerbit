import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/format/weight_unit.dart';
import '../../core/format/weight_unit_provider.dart';
import '../../core/theme/app_theme.dart';
import '../plan/training_plan.dart';
import '../workout/workout_log.dart';
import '../workout/workout_repository.dart';
import 'journal_detail_page.dart';
import 'training_stats.dart';

class TrainingStatsView extends ConsumerStatefulWidget {
  const TrainingStatsView({super.key});

  @override
  ConsumerState<TrainingStatsView> createState() => _TrainingStatsViewState();
}

class _TrainingStatsViewState extends ConsumerState<TrainingStatsView> {
  LiftType _lift = LiftType.squat;
  int _rangeDays = 90;

  @override
  Widget build(BuildContext context) {
    final logs = ref.watch(workoutLogsProvider);
    return logs.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => Center(child: Text('读取统计失败：$error')),
      data: (workouts) {
        final completed = workouts
            .where((workout) => workout.status == WorkoutStatus.completed)
            .toList();
        final cutoff = DateTime.now().subtract(Duration(days: _rangeDays));
        final filtered = completed
            .where((workout) => workout.date.isAfter(cutoff))
            .toList();
        final points = TrainingStats.forLift(filtered, _lift);
        final allPoints = TrainingStats.forLift(completed, _lift);
        final unit = ref.watch(weightUnitProvider);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            SegmentedButton<LiftType>(
              segments: const [
                ButtonSegment(value: LiftType.squat, label: Text('深蹲')),
                ButtonSegment(value: LiftType.bench, label: Text('卧推')),
                ButtonSegment(value: LiftType.deadlift, label: Text('硬拉')),
              ],
              selected: {_lift},
              onSelectionChanged: (selection) {
                setState(() => _lift = selection.first);
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: _rangeDays,
              decoration: const InputDecoration(labelText: '时间范围'),
              items: const [
                DropdownMenuItem(value: 30, child: Text('最近1个月')),
                DropdownMenuItem(value: 90, child: Text('最近3个月')),
                DropdownMenuItem(value: 365, child: Text('最近1年')),
                DropdownMenuItem(value: 3650, child: Text('全部记录')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _rangeDays = value);
              },
            ),
            const SizedBox(height: 8),
            const Text(
              '统计口径：已结束训练中的正式组（已勾选或已记录重量/次数）；热身组不计入容量与组数，递减组计入容量。',
              style: TextStyle(
                color: AppColors.steel,
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            if (points.isEmpty)
              _EmptyStats(
                hasHistory: allPoints.isNotEmpty,
                onShowAll: () => setState(() => _rangeDays = 3650),
              )
            else if (points.length == 1) ...[
              _SinglePointCard(
                title: '${_lift.label}训练容量',
                unit: unit.label,
                point: points.single,
                value: weightInUnit(points.single.volumeKg, unit),
                onTap: () => _openWorkout(points.single),
              ),
              const SizedBox(height: 14),
              _SinglePointCard(
                title: '${_lift.label}预估极限',
                unit: unit.label,
                point: points.single,
                value: weightInUnit(points.single.estimatedOneRepMaxKg, unit),
                onTap: () => _openWorkout(points.single),
              ),
            ] else ...[
              _ChartCard(
                title: '${_lift.label}训练容量',
                unit: unit.label,
                points: points,
                selector: (point) => weightInUnit(point.volumeKg, unit),
                onPointTap: (point) => _openWorkout(point),
              ),
              const SizedBox(height: 14),
              _ChartCard(
                title: '${_lift.label}预估极限',
                unit: unit.label,
                points: points,
                selector: (point) =>
                    weightInUnit(point.estimatedOneRepMaxKg, unit),
                onPointTap: (point) => _openWorkout(point),
              ),
            ],
          ],
        );
      },
    );
  }

  void _openWorkout(TrainingPoint point) {
    final unit = ref.read(weightUnitProvider);
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: ListTile(
          leading: const Icon(Icons.fitness_center, color: AppColors.ember),
          title: Text(DateFormat('M月d日').format(point.date)),
          subtitle: Text(
            '容量 ${_number(weightInUnit(point.volumeKg, unit))} ${unit.label}'
            ' · 预估极限 ${_number(weightInUnit(point.estimatedOneRepMaxKg, unit))} ${unit.label}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.pop(context);
            Navigator.of(this.context).push(
              MaterialPageRoute(
                builder: (context) => JournalDetailPage(
                  date: point.date,
                  workoutId: point.workoutId,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  String _number(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(1);
}

class _EmptyStats extends StatelessWidget {
  const _EmptyStats({required this.hasHistory, required this.onShowAll});

  final bool hasHistory;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.show_chart, size: 48, color: AppColors.ember),
            const SizedBox(height: 12),
            Text(
              hasHistory ? '所选时间范围内没有记录' : '这项动作还没有可统计的训练数据',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              hasHistory
                  ? '可以切换到「全部记录」查看更早的训练。'
                  : '结束一次训练并记录重量、次数后，容量和预估极限会出现在这里。',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.steel),
            ),
            if (hasHistory) ...[
              const SizedBox(height: 14),
              OutlinedButton(onPressed: onShowAll, child: const Text('查看全部记录')),
            ],
          ],
        ),
      ),
    );
  }
}

class _SinglePointCard extends StatelessWidget {
  const _SinglePointCard({
    required this.title,
    required this.unit,
    required this.point,
    required this.value,
    required this.onTap,
  });

  final String title;
  final String unit;
  final TrainingPoint point;
  final double value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '单位：$unit',
                style: const TextStyle(color: AppColors.steel, fontSize: 12),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _number(value),
                    style: AppType.dataHero.copyWith(
                      fontSize: 38,
                      color: AppColors.plateGreen,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      unit,
                      style: const TextStyle(
                        color: AppColors.steel,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    DateFormat('M月d日').format(point.date),
                    style: const TextStyle(color: AppColors.steel),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                '目前只有一次完成记录，完成下一次训练后这里会显示趋势曲线。',
                style: TextStyle(color: AppColors.steel, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _number(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(1);
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.unit,
    required this.points,
    required this.selector,
    required this.onPointTap,
  });

  final String title;
  final String unit;
  final List<TrainingPoint> points;
  final double Function(TrainingPoint) selector;
  final ValueChanged<TrainingPoint> onPointTap;

  @override
  Widget build(BuildContext context) {
    final spots = [
      for (var index = 0; index < points.length; index++)
        FlSpot(index.toDouble(), selector(points[index])),
    ];
    final peak = spots.fold<double>(
      0,
      (top, spot) => spot.y > top ? spot.y : top,
    );
    final latest = selector(points.last);
    final interval = (points.length / 4).ceil().clamp(1, 999999);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              '共 ${points.length} 次训练 · 最近 ${_number(latest)} $unit'
              ' · 最高 ${_number(peak)} $unit',
              style: const TextStyle(color: AppColors.steel, fontSize: 12),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 210,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: (points.length - 1).toDouble(),
                  minY: 0,
                  maxY: peak <= 0 ? 1 : peak * 1.2,
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: peak <= 0 ? 1 : peak / 4,
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: const AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 46,
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        interval: interval.toDouble(),
                        reservedSize: 30,
                        getTitlesWidget: (value, meta) {
                          final index = value.round();
                          if (index < 0 || index >= points.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              DateFormat('M/d').format(points[index].date),
                              style: const TextStyle(
                                color: AppColors.steel,
                                fontSize: 10,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    touchCallback: (event, response) {
                      final touched =
                          response?.lineBarSpots?.firstOrNull?.spotIndex;
                      if (event is FlTapUpEvent &&
                          touched != null &&
                          touched >= 0 &&
                          touched < points.length) {
                        onPointTap(points[touched]);
                      }
                    },
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: false,
                      barWidth: 3,
                      color: AppColors.ember,
                      dotData: const FlDotData(show: true),
                      belowBarData: BarAreaData(
                        show: true,
                        color: AppColors.ember.withValues(alpha: 0.12),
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

  String _number(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(1);
}
