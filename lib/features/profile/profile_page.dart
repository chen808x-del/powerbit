import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import 'profile_repository.dart';
import 'user_profile.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final profile = ref.watch(profileProvider);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
      children: [
        Text(
          '我的',
          style: theme.textTheme.headlineLarge?.copyWith(
            fontWeight: FontWeight.w900,
            letterSpacing: -1,
          ),
        ),
        const SizedBox(height: 18),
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
        const SizedBox(height: 16),
        const _SettingsTile(
          icon: Icons.auto_awesome,
          title: 'AI 接入设置',
          subtitle: '服务地址、模型和 API Key',
          route: '/profile/ai',
        ),
        const _SettingsTile(
          icon: Icons.file_copy_outlined,
          title: '自定义模板',
          subtitle: '导入图片、表格或文字计划',
          route: '/profile/templates',
        ),
        const _SettingsTile(
          icon: Icons.devices,
          title: '设备同步',
          subtitle: '同一 Wi-Fi 下与电脑同步',
          route: '/profile/sync',
        ),
        const _SettingsTile(
          icon: Icons.backup_outlined,
          title: '备份与恢复',
          subtitle: '导出完整本地数据',
          route: '/profile/backup',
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
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AppColors.ember.withValues(alpha: 0.14),
                child: const Icon(Icons.person, color: AppColors.ember),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      complete
                          ? '${profile!.gender} · ${profile!.age}岁'
                          : '完善个人资料',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      switch (state) {
                        _ProfileCardState.loading => '正在读取本地资料…',
                        _ProfileCardState.error => '读取失败，请稍后重试',
                        _ProfileCardState.complete =>
                          '${_number(profile!.heightCm)} cm · ${_number(profile!.weightKg)} kg',
                        _ProfileCardState.empty => '填写生日、性别、身高和体重',
                      },
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.steel,
                      ),
                    ),
                  ],
                ),
              ),
              if (state != _ProfileCardState.loading)
                const Icon(Icons.chevron_right, color: AppColors.steel),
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

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.route,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? route;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: Icon(icon, color: AppColors.ember),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        if (route != null) {
          context.push(route!);
        } else {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$title将在后续阶段接入')));
        }
      },
    );
  }
}
