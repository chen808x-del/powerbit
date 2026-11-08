import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/load_system.dart';
import '../../core/format/weight_unit.dart';
import '../../core/format/weight_unit_provider.dart';
import '../../core/theme/app_theme.dart';
import 'profile_repository.dart';
import 'user_profile.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final unit = ref.watch(weightUnitProvider);
    return ListView(
      padding: appPagePadding(context),
      children: [
        const AppPageHeader(
          title: '我的',
          subtitle: '个人数据、AI 与本地工具',
          accent: AppColors.plateGreen,
        ),
        const SizedBox(height: 20),
        profile.when(
          loading: () => const _ProfileCard(state: _ProfileCardState.loading),
          error: (error, stackTrace) =>
              _ProfileCard(state: _ProfileCardState.error),
          data: (value) => _ProfileCard(
            state: value?.isComplete == true
                ? _ProfileCardState.complete
                : _ProfileCardState.empty,
            profile: value,
            onTap: () => context.push('/profile/edit'),
          ),
        ),
        const SizedBox(height: 26),
        Text('教练与数据', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        SleeveSurface(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(
            children: [
              LoadedRow(
                icon: Icons.auto_awesome,
                title: 'AI 接入设置',
                subtitle: '服务地址、模型和 API Key',
                onTap: () => context.push('/profile/ai'),
              ),
              const Divider(),
              LoadedRow(
                icon: Icons.file_copy_outlined,
                title: '自定义模板',
                subtitle: '导入图片、表格或文字计划',
                onTap: () => context.push('/profile/templates'),
                color: AppColors.plateGreen,
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Text('训练偏好', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        SleeveSurface(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(
                Icons.straighten,
                color: AppColors.plateBlue,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '重量单位',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      '输入与统计按所选单位显示，数据仍以 kg 保存',
                      style: TextStyle(color: AppColors.steel, fontSize: 12),
                    ),
                  ],
                ),
              ),
              SegmentedButton<WeightUnit>(
                key: const ValueKey('weight-unit-switch'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: WeightUnit.kg, label: Text('kg')),
                  ButtonSegment(value: WeightUnit.lb, label: Text('lb')),
                ],
                selected: {unit},
                onSelectionChanged: (selection) => ref
                    .read(weightUnitProvider.notifier)
                    .setUnit(selection.first),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Text('设备与安全', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        SleeveSurface(
          accent: AppColors.loadingYellow,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(
            children: [
              LoadedRow(
                icon: Icons.devices,
                title: '设备同步',
                subtitle: '同一 Wi-Fi 下与电脑同步',
                onTap: () => context.push('/profile/sync'),
                color: AppColors.loadingYellow,
              ),
              const Divider(),
              LoadedRow(
                icon: Icons.backup_outlined,
                title: '备份与恢复',
                subtitle: '导出完整本地数据',
                onTap: () => context.push('/profile/backup'),
                color: AppColors.collarRed,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _ProfileCardState { loading, empty, complete, error }

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.state, this.profile, this.onTap});

  final _ProfileCardState state;
  final UserProfile? profile;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final complete = state == _ProfileCardState.complete;
    final accent = complete ? AppColors.plateGreen : AppColors.plateBlue;
    return Semantics(
      key: const ValueKey('profile-card'),
      button: onTap != null,
      label: complete ? '个人资料，点击编辑' : '完善个人资料',
      child: GestureDetector(
        onTap: onTap,
        child: SleeveSurface(
          color: AppColors.carbon,
          accent: accent,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  PlateDot(color: accent, size: 18),
                  const SizedBox(width: 9),
                  Text(
                    switch (state) {
                      _ProfileCardState.loading => '读取资料',
                      _ProfileCardState.error => '资料读取失败',
                      _ProfileCardState.complete => '选手档案',
                      _ProfileCardState.empty => '待完善档案',
                    },
                    style: const TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  if (state != _ProfileCardState.loading)
                    const Icon(
                      Icons.edit_outlined,
                      color: Colors.white70,
                      size: 20,
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                complete ? '${profile!.gender} · ${profile!.age}岁' : '完善个人资料',
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 14),
              if (complete)
                Row(
                  children: [
                    _ProfileMetric(
                      label: '身高',
                      value: _number(profile!.heightCm),
                      unit: 'cm',
                    ),
                    const SizedBox(width: 32),
                    _ProfileMetric(
                      label: '体重',
                      value: _number(profile!.weightKg),
                      unit: 'kg',
                    ),
                  ],
                )
              else
                Text(switch (state) {
                  _ProfileCardState.loading => '正在读取本地资料…',
                  _ProfileCardState.error => '读取失败，请稍后重试',
                  _ProfileCardState.complete => '',
                  _ProfileCardState.empty => '填写生日、性别、身高和体重',
                }, style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ),
      ),
    );
  }

  String _number(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString();
}

class _ProfileMetric extends StatelessWidget {
  const _ProfileMetric({
    required this.label,
    required this.value,
    required this.unit,
  });

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(value, style: AppType.dataLarge.copyWith(color: Colors.white)),
            const SizedBox(width: 4),
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                unit,
                style: AppType.dataSmall.copyWith(color: Colors.white54),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
