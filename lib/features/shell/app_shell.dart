import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../ai/ai_task_activity.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  static const destinations = [
    ('/', Icons.home_outlined, Icons.home, '首页'),
    ('/plan', Icons.calendar_month_outlined, Icons.calendar_month, '计划'),
    ('/journal', Icons.history_outlined, Icons.history, '日志'),
    ('/profile', Icons.person_outline, Icons.person, '我的'),
  ];

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  DateTime? _lastNotified;

  int get _selectedIndex {
    final index = AppShell.destinations.indexWhere(
      (item) => item.$1 == widget.location,
    );
    return index < 0 ? 0 : index;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AiTaskActivityState>(aiTaskActivityProvider, (previous, next) {
      final finishedAt = next.completedAt;
      if (finishedAt == null || finishedAt == _lastNotified) return;
      if (!next.isCompleted && !next.isFailed) return;
      _lastNotified = finishedAt;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        final route = next.isFailed && next.kind == AiTaskKind.planGeneration
            ? '/profile/ai'
            : next.route;
        if (next.isCompleted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(next.message ?? '${next.title}已完成'),
              action: route == null
                  ? null
                  : SnackBarAction(
                      label: next.isFailed ? '设置' : '查看',
                      onPressed: () => context.go(route),
                    ),
            ),
          );
        } else {
          messenger.showSnackBar(
            SnackBar(
              content: Text('AI 任务失败：${next.message ?? '请重试'}'),
              action: route == null
                  ? null
                  : SnackBarAction(
                      label: next.kind == AiTaskKind.planGeneration
                          ? '设置'
                          : '查看',
                      onPressed: () => context.go(route),
                    ),
            ),
          );
        }
      });
    });
    return Scaffold(
      body: SafeArea(child: widget.child),
      bottomNavigationBar: ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _NavigationLoadRail(selectedIndex: _selectedIndex),
            NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) =>
                  context.go(AppShell.destinations[index].$1),
              destinations: [
                for (final item in AppShell.destinations)
                  NavigationDestination(
                    icon: Icon(item.$2),
                    selectedIcon: Icon(item.$3),
                    label: item.$4,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NavigationLoadRail extends StatelessWidget {
  const _NavigationLoadRail({required this.selectedIndex});

  final int selectedIndex;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: const ValueKey('navigation-load-rail'),
      label: '当前页面导航',
      child: SizedBox(
        height: 3,
        child: Row(
          children: [
            for (var index = 0; index < AppShell.destinations.length; index++)
              Expanded(
                child: AnimatedContainer(
                  duration: AppMotion.respectingReducedMotion(
                    context,
                    AppMotion.quick,
                  ),
                  margin: EdgeInsets.only(
                    left: index == 0 ? 0 : 1.5,
                    right: index == AppShell.destinations.length - 1 ? 0 : 1.5,
                  ),
                  color: index == selectedIndex
                      ? AppColors.plateBlue
                      : Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
