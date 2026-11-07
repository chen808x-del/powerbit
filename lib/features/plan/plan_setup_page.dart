import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/design/load_system.dart';
import '../../core/theme/app_theme.dart';
import '../ai/ai_gateway.dart';
import '../ai/plan_generation_service.dart';
import '../profile/profile_repository.dart';
import '../profile/user_profile.dart';
import '../templates/custom_template_repository.dart';
import 'plan_models.dart';
import 'plan_repository.dart';

class PlanSetupPage extends ConsumerStatefulWidget {
  const PlanSetupPage({super.key});

  @override
  ConsumerState<PlanSetupPage> createState() => _PlanSetupPageState();
}

class _PlanSetupPageState extends ConsumerState<PlanSetupPage> {
  static const _stepTitles = [
    '训练任务',
    '计划长度',
    '减载安排',
    '最好成绩',
    '动作卡点',
    '伤病与当前状态',
    '训练条件',
    '计划模板',
    '确认配置',
  ];

  final _squatWeight = TextEditingController();
  final _benchWeight = TextEditingController();
  final _deadliftWeight = TextEditingController();
  final _recentInjuryDescription = TextEditingController();
  final _stopDays = TextEditingController(text: '1');
  final _templateCorrection = TextEditingController();

  PlanDraft _draft = PlanDraft();
  bool _ready = false;
  bool _saving = false;
  bool _generating = false;
  bool _templateLoading = false;
  bool _templateNeedsCorrection = false;
  String? _templateExplanation;
  String? _templateError;
  int _step = 0;
  String _startChoice = 'futureDate';

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  @override
  void dispose() {
    for (final controller in [
      _squatWeight,
      _benchWeight,
      _deadliftWeight,
      _recentInjuryDescription,
      _stopDays,
      _templateCorrection,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final draft = await ref.read(planDraftProvider.notifier).ensureDraft();
    if (!mounted) {
      return;
    }
    _setLiftControllers(draft);
    _recentInjuryDescription.text = draft.recentInjuryDescription ?? '';
    setState(() {
      _draft = draft;
      _ready = true;
    });
  }

  void _setLiftControllers(PlanDraft draft) {
    _squatWeight.text = _formatNumber(draft.squat.weightKg);
    _benchWeight.text = _formatNumber(draft.bench.weightKg);
    _deadliftWeight.text = _formatNumber(draft.deadlift.weightKg);
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_stepTitles[_step]),
        leading: IconButton(
          tooltip: '返回首页',
          onPressed: _generating ? null : _goHome,
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                child: LoadTrack(
                  value: (_step + 1) / _stepTitles.length,
                  segments: _stepTitles.length,
                  height: 6,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
                child: Row(
                  children: [
                    Text(
                      '步骤 ${_step + 1} / ${_stepTitles.length}',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const Spacer(),
                    const Text(
                      '已自动保存草稿',
                      style: TextStyle(color: AppColors.steel, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: AnimatedSwitcher(
                      duration: AppMotion.respectingReducedMotion(
                        context,
                        AppMotion.standard,
                      ),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: KeyedSubtree(
                        key: ValueKey(_step),
                        child: _buildStep(),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_generating)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0x99000000),
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 24,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 18),
                          Text(
                            '计划生成中，请耐心等待',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text('请勿关闭页面'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Row(
          children: [
            if (_step > 0)
              Expanded(
                child: OutlinedButton(
                  onPressed: _previousStep,
                  child: const Text('上一步'),
                ),
              ),
            if (_step > 0) const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: _saving || _generating ? null : _next,
                child: Text(
                  _generating
                      ? '正在生成…'
                      : _step == _stepTitles.length - 1
                      ? '生成训练计划'
                      : '下一步',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep() {
    return switch (_step) {
      0 => _taskCycles(),
      1 => _planLength(),
      2 => _deloadFrequency(),
      3 => _bestLifts(),
      4 => _stickingPoints(),
      5 => _injuriesAndStatus(),
      6 => _trainingConditions(),
      7 => _templateSelection(),
      _ => _review(),
    };
  }

  Widget _taskCycles() {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          '训练需要包含哪些周期？',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        const Text('可多选，AI 会根据总周数分配训练阶段。'),
        const SizedBox(height: 24),
        for (final cycle in ['储备期', '强化期', 'Peaking'])
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: CheckboxListTile(
              value: _draft.cycles.contains(cycle),
              onChanged: (selected) {
                final cycles = {..._draft.cycles};
                if (selected == true) {
                  cycles.add(cycle);
                } else {
                  cycles.remove(cycle);
                }
                _update(_draft.copyWith(cycles: cycles));
              },
              title: Text(cycle),
              subtitle: Text(switch (cycle) {
                '储备期' => '建立训练容量、技术和肌肉基础',
                '强化期' => '提高训练强度与专项表现',
                _ => '逐步降低容量，提升比赛状态',
              }),
              controlAffinity: ListTileControlAffinity.trailing,
            ),
          ),
        const SizedBox(height: 12),
        Card(
          child: CheckboxListTile(
            title: const Text('包含回归期'),
            subtitle: const Text('在停训或伤病后逐步恢复训练负荷'),
            value: _draft.includeRegression,
            onChanged: (value) {
              _update(_draft.copyWith(includeRegression: value ?? false));
            },
            controlAffinity: ListTileControlAffinity.trailing,
          ),
        ),
      ],
    );
  }

  Widget _planLength() {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          '你希望设计几周的训练计划？',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 32),
        Center(
          child: Text(
            '${_draft.weeks} 周',
            style: theme.textTheme.displaySmall?.copyWith(
              color: AppColors.ember,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        Slider(
          value: _draft.weeks.toDouble(),
          min: 4,
          max: 12,
          divisions: 8,
          label: '${_draft.weeks}周',
          onChanged: (value) {
            _update(_draft.copyWith(weeks: value.round()));
          },
        ),
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text('4周'), Text('12周')],
        ),
      ],
    );
  }

  Widget _deloadFrequency() {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          '你希望多久安排一次减载周？',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        const Text('减载周会降低训练压力，帮助疲劳恢复。'),
        const SizedBox(height: 24),
        for (final item in <(String, int?)>[
          ('每2周减载', 2),
          ('每3周减载', 3),
          ('每4周减载', 4),
          ('不减载', null),
        ])
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              onTap: () {
                _update(
                  item.$2 == null
                      ? _draft.copyWith(clearDeload: true)
                      : _draft.copyWith(deloadEvery: item.$2),
                );
              },
              title: Text(item.$1),
              trailing: Icon(
                _draft.deloadEvery == item.$2
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: _draft.deloadEvery == item.$2
                    ? AppColors.ember
                    : AppColors.steel,
              ),
            ),
          ),
      ],
    );
  }

  Widget _bestLifts() {
    final profile = ref.watch(profileProvider);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: profile.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, stackTrace) => Text('读取个人资料失败：$error'),
              data: (value) => value?.isComplete == true
                  ? _profileSummary(value!)
                  : _profilePrompt(),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          '最近3个月最好成绩',
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        _LiftEditor(
          title: '深蹲',
          styles: const ['低杆', '高杠'],
          selectedStyle: _draft.squat.style,
          weight: _squatWeight,
          reps: _draft.squat.reps,
          rpe: _draft.squat.rpe,
          onStyleChanged: (style) => _updateLift('squat', style: style),
          onRepsChanged: (reps) => _updateLift('squat', reps: reps),
          onRpeChanged: (rpe) => _updateLift('squat', rpe: rpe),
        ),
        _LiftEditor(
          title: '卧推',
          styles: const ['宽握', '窄握'],
          selectedStyle: _draft.bench.style,
          weight: _benchWeight,
          reps: _draft.bench.reps,
          rpe: _draft.bench.rpe,
          onStyleChanged: (style) => _updateLift('bench', style: style),
          onRepsChanged: (reps) => _updateLift('bench', reps: reps),
          onRpeChanged: (rpe) => _updateLift('bench', rpe: rpe),
        ),
        _LiftEditor(
          title: '硬拉',
          styles: const ['传统', '相扑'],
          selectedStyle: _draft.deadlift.style,
          weight: _deadliftWeight,
          reps: _draft.deadlift.reps,
          rpe: _draft.deadlift.rpe,
          onStyleChanged: (style) => _updateLift('deadlift', style: style),
          onRepsChanged: (reps) => _updateLift('deadlift', reps: reps),
          onRpeChanged: (rpe) => _updateLift('deadlift', rpe: rpe),
        ),
      ],
    );
  }

  Widget _profileSummary(UserProfile profile) {
    return Row(
      children: [
        const Icon(Icons.check_circle, color: AppColors.ember),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            '${profile.gender} · ${profile.age}岁 · ${_formatNumber(profile.heightCm)} cm · ${_formatNumber(profile.weightKg)} kg',
          ),
        ),
        TextButton(
          onPressed: () => context.push('/profile/edit'),
          child: const Text('修改'),
        ),
      ],
    );
  }

  Widget _profilePrompt() {
    return Row(
      children: [
        const Icon(Icons.info_outline, color: AppColors.ember),
        const SizedBox(width: 12),
        const Expanded(child: Text('个人资料尚未完整，需要先填写。')),
        TextButton(
          onPressed: () => context.push('/profile/edit'),
          child: const Text('去填写'),
        ),
      ],
    );
  }

  Widget _stickingPoints() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('选择每项动作最容易失败的位置。'),
        const SizedBox(height: 18),
        _StickingPointField(
          title: '深蹲卡点',
          value: _draft.squatStickingPoint,
          options: const ['底部启动', '中段', '无', '其他'],
          onChanged: (value) => _setStickingPoint('squat', value),
        ),
        _StickingPointField(
          title: '卧推卡点',
          value: _draft.benchStickingPoint,
          options: const ['底部', '中段', '锁定', '无', '其他'],
          onChanged: (value) => _setStickingPoint('bench', value),
        ),
        _StickingPointField(
          title: '硬拉卡点',
          value: _draft.deadliftStickingPoint,
          options: const ['启动', '锁定', '无', '其他'],
          onChanged: (value) => _setStickingPoint('deadlift', value),
        ),
      ],
    );
  }

  Widget _injuriesAndStatus() {
    final injured = _draft.injuries.where((item) => item.area != '无').toList();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          '伤病部位',
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final area in ['无', '肩膀', '二头', '三头', '背', '膝盖', '髋', '其他'])
              FilterChip(
                label: Text(area),
                selected:
                    injured.any((item) => item.area == area) ||
                    (area == '无' && injured.isEmpty),
                onSelected: (selected) => _toggleInjury(area, selected),
              ),
          ],
        ),
        const SizedBox(height: 24),
        _YesNoSection(
          title: '是否有停训？',
          value: _draft.stoppedTraining,
          onChanged: (value) {
            _update(
              value
                  ? _draft.copyWith(stoppedTraining: true)
                  : _draft.copyWith(
                      stoppedTraining: false,
                      clearStopTrainingDuration: true,
                    ),
            );
          },
          child: _draft.stoppedTraining
              ? DropdownButtonFormField<String>(
                  initialValue: _draft.stopTrainingDuration ?? '1个月',
                  decoration: const InputDecoration(labelText: '停训时间'),
                  items: const [
                    DropdownMenuItem(value: '1个月', child: Text('1个月')),
                    DropdownMenuItem(value: '2个月', child: Text('2个月')),
                    DropdownMenuItem(value: '3个月以上', child: Text('3个月以上')),
                  ],
                  onChanged: (value) {
                    _update(_draft.copyWith(stopTrainingDuration: value));
                  },
                )
              : null,
        ),
        _YesNoSection(
          title: '最近是否有受伤？',
          value: _draft.recentInjury,
          onChanged: (value) {
            _update(
              value
                  ? _draft.copyWith(recentInjury: true)
                  : _draft.copyWith(
                      recentInjury: false,
                      clearRecentInjury: true,
                    ),
            );
          },
          child: _draft.recentInjury
              ? Column(
                  children: [
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _draft.recentInjuryTime ?? '一周前',
                      decoration: const InputDecoration(labelText: '受伤时间'),
                      items: const [
                        DropdownMenuItem(value: '一周前', child: Text('一周前')),
                        DropdownMenuItem(value: '二周前', child: Text('二周前')),
                        DropdownMenuItem(value: '三周前', child: Text('三周前')),
                        DropdownMenuItem(value: '超过三周', child: Text('超过三周')),
                      ],
                      onChanged: (value) {
                        _update(_draft.copyWith(recentInjuryTime: value));
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _draft.recentInjuryFeeling ?? '轻微不适',
                      decoration: const InputDecoration(labelText: '现在感受'),
                      items: const [
                        DropdownMenuItem(value: '明显不适', child: Text('明显不适')),
                        DropdownMenuItem(value: '轻微不适', child: Text('轻微不适')),
                        DropdownMenuItem(value: '无明显不适', child: Text('无明显不适')),
                      ],
                      onChanged: (value) {
                        _update(_draft.copyWith(recentInjuryFeeling: value));
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _recentInjuryDescription,
                      decoration: const InputDecoration(labelText: '具体情况'),
                      maxLines: 3,
                      onChanged: (value) {
                        _update(
                          _draft.copyWith(recentInjuryDescription: value),
                        );
                      },
                    ),
                  ],
                )
              : null,
        ),
        const SizedBox(height: 4),
        Card(
          child: CheckboxListTile(
            title: const Text('近2周是否比过赛？'),
            value: _draft.competedRecently,
            onChanged: (value) {
              _update(_draft.copyWith(competedRecently: value ?? false));
            },
            controlAffinity: ListTileControlAffinity.trailing,
          ),
        ),
      ],
    );
  }

  Widget _trainingConditions() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        DropdownButtonFormField<int>(
          initialValue: _draft.trainingDaysPerWeek,
          decoration: const InputDecoration(labelText: '一周训练天数'),
          items: [
            for (var day = 1; day <= 7; day++)
              DropdownMenuItem(value: day, child: Text('$day天')),
          ],
          onChanged: (value) {
            if (value == null) return;
            _update(_draft.copyWith(trainingDaysPerWeek: value));
          },
        ),
        const SizedBox(height: 16),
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
          selected: {_draft.scheduleMode},
          onSelectionChanged: (selection) {
            _update(_draft.copyWith(scheduleMode: selection.first));
          },
        ),
        const SizedBox(height: 16),
        if (_draft.scheduleMode == PlanScheduleMode.weekdays) ...[
          const Text('选择具体训练星期'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final day in [1, 2, 3, 4, 5, 6, 7])
                FilterChip(
                  label: Text(
                    const ['一', '二', '三', '四', '五', '六', '日'][day - 1],
                  ),
                  selected: _draft.trainingWeekdays.contains(day),
                  onSelected: (selected) {
                    final days = {..._draft.trainingWeekdays};
                    selected ? days.add(day) : days.remove(day);
                    _update(_draft.copyWith(trainingWeekdays: days));
                  },
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _startChoice,
          decoration: const InputDecoration(labelText: '开始时间选择方式'),
          items: const [
            DropdownMenuItem(value: 'futureDate', child: Text('选择具体日期')),
            DropdownMenuItem(value: 'daysLater', child: Text('若干天后开始')),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _startChoice = value);
          },
        ),
        const SizedBox(height: 12),
        if (_startChoice == 'futureDate')
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            tileColor: AppColors.steel.withValues(alpha: 0.08),
            title: const Text('开始日期'),
            subtitle: Text(DateFormat('yyyy年M月d日').format(_draft.startDate)),
            trailing: const Icon(Icons.calendar_today_outlined),
            onTap: _chooseStartDate,
          )
        else
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _stopDays,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '几天后开始'),
                  onChanged: (_) => _applyDaysLater(),
                ),
              ),
              const SizedBox(width: 12),
              const Text('天后'),
            ],
          ),
        const SizedBox(height: 18),
        DropdownButtonFormField<int>(
          initialValue: _draft.sessionMinutes,
          decoration: const InputDecoration(labelText: '每次训练时间'),
          items: const [
            DropdownMenuItem(value: 30, child: Text('30分钟')),
            DropdownMenuItem(value: 45, child: Text('45分钟')),
            DropdownMenuItem(value: 60, child: Text('60分钟')),
            DropdownMenuItem(value: 75, child: Text('75分钟')),
            DropdownMenuItem(value: 90, child: Text('90分钟')),
            DropdownMenuItem(value: 120, child: Text('90分钟以上')),
          ],
          onChanged: (value) {
            if (value != null) {
              _update(_draft.copyWith(sessionMinutes: value));
            }
          },
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _draft.sleep,
          decoration: const InputDecoration(labelText: '睡眠'),
          items: const [
            DropdownMenuItem(value: '低于6小时', child: Text('低于6小时')),
            DropdownMenuItem(value: '6到6.5小时', child: Text('6到6.5小时')),
            DropdownMenuItem(value: '7到7.5小时', child: Text('7到7.5小时')),
            DropdownMenuItem(value: '8到8.5小时', child: Text('8到8.5小时')),
            DropdownMenuItem(value: '9小时以上', child: Text('9小时以上')),
          ],
          onChanged: (value) {
            if (value != null) _update(_draft.copyWith(sleep: value));
          },
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _draft.stress,
          decoration: const InputDecoration(labelText: '压力'),
          items: const [
            DropdownMenuItem(value: '低', child: Text('低')),
            DropdownMenuItem(value: '中', child: Text('中')),
            DropdownMenuItem(value: '高', child: Text('高')),
          ],
          onChanged: (value) {
            if (value != null) _update(_draft.copyWith(stress: value));
          },
        ),
      ],
    );
  }

  Widget _templateSelection() {
    final templates = ref.watch(customTemplatesProvider);
    final customNames =
        templates.value
            ?.map((template) => template.name)
            .toList(growable: false) ??
        const <String>[];
    final names = ['531', 'Sheiko', 'RTS', ...customNames];
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          '选择计划模板',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        const Text('AI 会在生成计划前解释模板，并由你确认理解是否正确。'),
        const SizedBox(height: 20),
        for (final name in names)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              onTap: () {
                setState(() {
                  _draft = _draft.copyWith(
                    templateName: name,
                    templateExplanationConfirmed: false,
                  );
                  _templateExplanation = null;
                  _templateError = null;
                  _templateNeedsCorrection = false;
                });
              },
              title: Text(name),
              subtitle: Text(switch (name) {
                '531' => '以主要动作训练 Max 和辅助训练构成',
                'Sheiko' => '高训练频率和高容量周期结构',
                'RTS' => '以 RPE 自动调节训练强度',
                _ => '从“我的 > 自定义模板”导入',
              }),
              trailing: Icon(
                _draft.templateName == name
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: _draft.templateName == name
                    ? AppColors.ember
                    : AppColors.steel,
              ),
            ),
          ),
        const SizedBox(height: 8),
        if (_draft.templateExplanationConfirmed)
          const Card(
            child: ListTile(
              leading: Icon(Icons.check_circle, color: AppColors.plateGreen),
              title: Text('模板理解已确认'),
            ),
          )
        else
          FilledButton(
            onPressed: _templateLoading ? null : _explainTemplate,
            child: Text(_templateLoading ? 'AI 正在解释…' : '让 AI 解释当前模板'),
          ),
        if (_templateExplanation != null) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'AI 对模板的理解',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  SelectableText(_templateExplanation!),
                  const SizedBox(height: 16),
                  const Text('这个描述是否正确？'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _templateLoading
                              ? null
                              : () => setState(
                                  () => _templateNeedsCorrection = true,
                                ),
                          child: const Text('否'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: _templateLoading
                              ? null
                              : _confirmTemplateExplanation,
                          child: const Text('是'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        if (_templateNeedsCorrection) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _templateCorrection,
            maxLines: 3,
            decoration: const InputDecoration(labelText: '哪里说错了？'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _templateLoading ? null : _explainTemplateCorrection,
            child: const Text('提交修正并重新解释'),
          ),
        ],
        if (_templateError != null) ...[
          const SizedBox(height: 10),
          Text(
            _templateError!,
            style: const TextStyle(color: AppColors.collarRed),
          ),
        ],
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => context.push('/profile/templates/import'),
          icon: const Icon(Icons.add),
          label: const Text('导入新的自定义模板'),
        ),
      ],
    );
  }

  Future<void> _explainTemplate() async {
    await _requestTemplateExplanation();
  }

  Future<void> _explainTemplateCorrection() async {
    if (_templateCorrection.text.trim().isEmpty) {
      _message('请说明哪里说错了');
      return;
    }
    await _requestTemplateExplanation(
      correction: _templateCorrection.text.trim(),
    );
  }

  Future<void> _requestTemplateExplanation({String correction = ''}) async {
    setState(() {
      _templateLoading = true;
      _templateError = null;
    });
    try {
      final customTemplates =
          ref.read(customTemplatesProvider).value ?? const [];
      String? customContent;
      String? customDescription;
      for (final template in customTemplates) {
        if (template.name == _draft.templateName) {
          customContent = template.content;
          customDescription = template.description;
          break;
        }
      }
      final description = [
        customDescription ?? '',
        customContent ?? '',
        if (correction.isNotEmpty) '用户修正：$correction',
      ].where((item) => item.isNotEmpty).join('\n');
      final explanation = await ref
          .read(planGenerationServiceProvider)
          .explainTemplate(
            templateName: _draft.templateName,
            description: description,
          );
      if (!mounted) return;
      setState(() {
        _templateExplanation = explanation;
        _templateNeedsCorrection = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _templateError = error is AiRequestException ? error.message : '$error';
      });
    } finally {
      if (mounted) setState(() => _templateLoading = false);
    }
  }

  void _confirmTemplateExplanation() {
    _update(_draft.copyWith(templateExplanationConfirmed: true));
  }

  Widget _review() {
    final sessions = PlanScheduleGenerator().generate(
      startDate: _draft.startDate,
      mode: _draft.scheduleMode,
      weeks: _draft.weeks,
      trainingDaysPerWeek: _draft.trainingDaysPerWeek,
      weekdays: _draft.trainingWeekdays,
      deloadEvery: _draft.deloadEvery,
    );
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Icon(Icons.task_alt, size: 56, color: AppColors.ember),
        const SizedBox(height: 12),
        Text(
          '计划输入已完成',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                _ReviewRow(label: '周期', value: _draft.cycles.join('、')),
                _ReviewRow(label: '长度', value: '${_draft.weeks}周'),
                _ReviewRow(
                  label: '减载',
                  value: _draft.deloadEvery == null
                      ? '不减载'
                      : '每${_draft.deloadEvery}周',
                ),
                _ReviewRow(label: '模板', value: _draft.templateName),
                _ReviewRow(
                  label: '日程',
                  value:
                      '${_draft.scheduleMode.label} · 每周${_draft.trainingDaysPerWeek}练',
                ),
                _ReviewRow(
                  label: '开始',
                  value: DateFormat('yyyy年M月d日').format(_draft.startDate),
                ),
                _ReviewRow(label: '训练次数', value: '${sessions.length}次'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '前三次训练日期',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                for (final session in sessions.take(3))
                  Text(
                    '第${session.week}周 · ${DateFormat('M月d日').format(session.date)} ${_weekdayName(session.date.weekday)}',
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'AI 生成和确认将在下一阶段接入。当前配置会保存在本机。',
          style: TextStyle(color: AppColors.steel),
        ),
      ],
    );
  }

  void _update(PlanDraft draft) {
    setState(() => _draft = draft);
  }

  void _updateLift(String lift, {String? style, int? reps, double? rpe}) {
    final weight = double.tryParse(
      (lift == 'squat'
              ? _squatWeight
              : lift == 'bench'
              ? _benchWeight
              : _deadliftWeight)
          .text,
    );
    final current = switch (lift) {
      'squat' => _draft.squat,
      'bench' => _draft.bench,
      _ => _draft.deadlift,
    };
    final result = LiftResult(
      style: style ?? current.style,
      weightKg: weight ?? current.weightKg,
      reps: reps ?? current.reps,
      rpe: rpe ?? current.rpe,
    );
    switch (lift) {
      case 'squat':
        _update(_draft.copyWith(squat: result));
      case 'bench':
        _update(_draft.copyWith(bench: result));
      default:
        _update(_draft.copyWith(deadlift: result));
    }
  }

  Future<void> _setStickingPoint(String lift, String? value) async {
    if (value == null) return;
    String? detail;
    if (value == '其他') {
      detail = await _askText(
        title:
            '请描述${switch (lift) {
              'squat' => '深蹲',
              'bench' => '卧推',
              _ => '硬拉',
            }}卡点',
        hint: '例如：上升过程右侧膝盖内扣',
      );
      if (detail == null) return;
    }
    final details = {..._draft.stickingPointDetails};
    if (detail != null) {
      details[lift] = detail;
    } else {
      details.remove(lift);
    }
    _update(switch (lift) {
      'squat' => _draft.copyWith(
        squatStickingPoint: value,
        stickingPointDetails: details,
      ),
      'bench' => _draft.copyWith(
        benchStickingPoint: value,
        stickingPointDetails: details,
      ),
      _ => _draft.copyWith(
        deadliftStickingPoint: value,
        stickingPointDetails: details,
      ),
    });
  }

  void _toggleInjury(String area, bool selected) {
    final injuries = [..._draft.injuries];
    if (area == '无') {
      _update(_draft.copyWith(injuries: const []));
      return;
    }
    injuries.removeWhere((item) => item.area == '无');
    if (selected) {
      if (!injuries.any((item) => item.area == area)) {
        injuries.add(InjuryInfo(area: area, description: ''));
      }
    } else {
      injuries.removeWhere((item) => item.area == area);
    }
    _update(_draft.copyWith(injuries: injuries));
  }

  Future<void> _chooseStartDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _draft.startDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (selected != null) {
      _update(_draft.copyWith(startDate: dateOnly(selected)));
    }
  }

  void _applyDaysLater() {
    final days = int.tryParse(_stopDays.text);
    if (days != null && days > 0) {
      _update(
        _draft.copyWith(
          startDate: dateOnly(DateTime.now().add(Duration(days: days))),
        ),
      );
    }
  }

  void _previousStep() {
    setState(() => _step--);
  }

  Future<void> _goHome() async {
    await ref.read(planDraftProvider.notifier).save(_draft);
    if (mounted) context.go('/');
  }

  Future<void> _next() async {
    if (!await _validateStep()) {
      return;
    }
    _saving = true;
    setState(() {});
    try {
      await ref.read(planDraftProvider.notifier).save(_draft);
      if (_step == _stepTitles.length - 1) {
        await _generatePlan();
      } else {
        setState(() => _step++);
      }
    } finally {
      _saving = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _generatePlan() async {
    final profile = ref.read(profileProvider).value;
    if (profile?.isComplete != true) {
      _message('个人资料不完整，无法生成计划');
      return;
    }
    setState(() => _generating = true);
    try {
      final plan = await ref
          .read(planGenerationServiceProvider)
          .generatePlan(draft: _draft, profile: profile!);
      ref.read(planRepositoryProvider).saveCandidate(plan);
      ref.invalidate(candidatePlanProvider);
      if (mounted) {
        context.pushReplacement('/plan/generated');
      }
    } on Object catch (error) {
      if (!mounted) return;
      final message = error is AiRequestException ? error.message : '$error';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('生成失败：$message'),
          action: SnackBarAction(
            label: 'AI 设置',
            onPressed: () => context.push('/profile/ai'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<bool> _validateStep() async {
    switch (_step) {
      case 0:
        if (_draft.cycles.isEmpty) {
          _message('请至少选择一个训练周期');
          return false;
        }
      case 3:
        final profile = ref.read(profileProvider).value;
        if (profile?.isComplete != true) {
          _message('请先完善个人资料');
          return false;
        }
        if (!_validLift(_squatWeight, _draft.squat.reps, _draft.squat.rpe) ||
            !_validLift(_benchWeight, _draft.bench.reps, _draft.bench.rpe) ||
            !_validLift(
              _deadliftWeight,
              _draft.deadlift.reps,
              _draft.deadlift.rpe,
            )) {
          _message('请填写有效重量，并选择次数和5到10之间的RPE');
          return false;
        }
        _updateLift('squat');
        _updateLift('bench');
        _updateLift('deadlift');
      case 5:
        final injuries = [..._draft.injuries];
        for (var index = 0; index < injuries.length; index++) {
          if (injuries[index].description.trim().isEmpty) {
            final detail = await _askText(
              title: '描述${injuries[index].area}的症状',
              hint: '例如：深蹲到底部时轻微疼痛，持续约一周',
            );
            if (detail == null || detail.trim().isEmpty) {
              _message('需要填写受伤部位的具体症状');
              return false;
            }
            injuries[index] = InjuryInfo(
              area: injuries[index].area,
              description: detail,
            );
          }
        }
        _update(_draft.copyWith(injuries: injuries));
        if (_draft.recentInjury &&
            (_recentInjuryDescription.text.trim().isEmpty ||
                _draft.recentInjuryTime == null ||
                _draft.recentInjuryFeeling == null)) {
          _message('请完整填写近期受伤情况');
          return false;
        }
      case 6:
        if (_draft.scheduleMode == PlanScheduleMode.weekdays &&
            _draft.trainingWeekdays.length != _draft.trainingDaysPerWeek) {
          _message('选择的星期数量必须与每周训练天数一致');
          return false;
        }
        if (_draft.scheduleMode == PlanScheduleMode.interval) {
          _applyDaysLater();
        }
      case 7:
        if (!_draft.templateExplanationConfirmed) {
          _message('请先让 AI 解释模板并确认理解正确');
          return false;
        }
    }
    return true;
  }

  bool _validLift(TextEditingController weight, int reps, double rpe) {
    final w = double.tryParse(weight.text);
    return w != null &&
        w > 0 &&
        reps >= 1 &&
        reps <= 15 &&
        rpe >= 5 &&
        rpe <= 10 &&
        ((rpe * 2).roundToDouble() == rpe * 2);
  }

  Future<String?> _askText({
    required String title,
    required String hint,
  }) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('确认'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _formatNumber(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';

  String _weekdayName(int weekday) {
    return const ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'][weekday - 1];
  }
}

class _LiftEditor extends StatelessWidget {
  const _LiftEditor({
    required this.title,
    required this.styles,
    required this.selectedStyle,
    required this.weight,
    required this.reps,
    required this.rpe,
    required this.onStyleChanged,
    required this.onRepsChanged,
    required this.onRpeChanged,
  });

  final String title;
  final List<String> styles;
  final String selectedStyle;
  final TextEditingController weight;
  final int reps;
  final double rpe;
  final ValueChanged<String> onStyleChanged;
  final ValueChanged<int> onRepsChanged;
  final ValueChanged<double> onRpeChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: selectedStyle,
              decoration: const InputDecoration(labelText: '动作技术'),
              items: [
                for (final style in styles)
                  DropdownMenuItem(value: style, child: Text(style)),
              ],
              onChanged: (value) {
                if (value != null) onStyleChanged(value);
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: weight,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: '重量',
                      suffixText: 'kg',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: reps,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '次数'),
                    items: [
                      for (var value = 1; value <= 15; value++)
                        DropdownMenuItem(value: value, child: Text('$value')),
                    ],
                    onChanged: (value) {
                      if (value != null) onRepsChanged(value);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<double>(
                    initialValue: rpe,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'RPE'),
                    items: [
                      for (var half = 10; half <= 20; half++)
                        DropdownMenuItem(
                          value: half / 2,
                          child: Text(_formatRpe(half / 2)),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) onRpeChanged(value);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _formatRpe(double value) {
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toStringAsFixed(1);
  }
}

class _StickingPointField extends StatelessWidget {
  const _StickingPointField({
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String title;
  final String value;
  final List<String> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DropdownButtonFormField<String>(
        initialValue: value,
        decoration: InputDecoration(labelText: title),
        items: [
          for (final option in options)
            DropdownMenuItem(value: option, child: Text(option)),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

class _YesNoSection extends StatelessWidget {
  const _YesNoSection({
    required this.title,
    required this.value,
    required this.onChanged,
    this.child,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          CheckboxListTile(
            title: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text('勾选表示“是”'),
            value: value,
            onChanged: (selected) => onChanged(selected ?? false),
            controlAffinity: ListTileControlAffinity.trailing,
          ),
          if (child != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: child,
            ),
        ],
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            child: Text(label, style: const TextStyle(color: AppColors.steel)),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
