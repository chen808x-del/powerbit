import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  static const destinations = [
    ('/', Icons.home_outlined, Icons.home, '首页'),
    ('/plan', Icons.calendar_month_outlined, Icons.calendar_month, '计划'),
    ('/journal', Icons.history_outlined, Icons.history, '日志'),
    ('/profile', Icons.person_outline, Icons.person, '我的'),
  ];

  int get _selectedIndex {
    final index = destinations.indexWhere((item) => item.$1 == location);
    return index < 0 ? 0 : index;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: child),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => context.go(destinations[index].$1),
        destinations: [
          for (final item in destinations)
            NavigationDestination(
              icon: Icon(item.$2),
              selectedIcon: Icon(item.$3),
              label: item.$4,
            ),
        ],
      ),
    );
  }
}
