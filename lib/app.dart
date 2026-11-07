import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/theme/app_theme.dart';
import 'features/ai/ai_settings_page.dart';
import 'features/backup/backup_page.dart';
import 'features/home/home_page.dart';
import 'features/journal/journal_page.dart';
import 'features/plan/plan_page.dart';
import 'features/plan/plan_preview_page.dart';
import 'features/plan/generated_plan_page.dart';
import 'features/plan/plan_setup_page.dart';
import 'features/profile/profile_edit_page.dart';
import 'features/profile/profile_page.dart';
import 'features/shell/app_shell.dart';
import 'features/templates/template_import_page.dart';
import 'features/templates/template_list_page.dart';
import 'features/sync/sync_page.dart';
import 'features/workout/workout_page.dart';

class PowerliftingApp extends StatefulWidget {
  const PowerliftingApp({super.key});

  @override
  State<PowerliftingApp> createState() => _PowerliftingAppState();
}

class _PowerliftingAppState extends State<PowerliftingApp> {
  late final GoRouter _router = _buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'powerbit',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: _router,
    );
  }
}

GoRouter _buildRouter() {
  return GoRouter(
    initialLocation: '/',
    routes: [
      ShellRoute(
        builder: (context, state, child) {
          return AppShell(location: state.uri.path, child: child);
        },
        routes: [
          GoRoute(
            path: '/',
            name: 'home',
            builder: (context, state) => const HomePage(),
          ),
          GoRoute(
            path: '/plan',
            name: 'plan',
            builder: (context, state) => const PlanPage(),
          ),
          GoRoute(
            path: '/journal',
            name: 'journal',
            builder: (context, state) => const JournalPage(),
          ),
          GoRoute(
            path: '/profile',
            name: 'profile',
            builder: (context, state) => const ProfilePage(),
          ),
        ],
      ),
      GoRoute(
        path: '/plan/setup',
        name: 'plan-setup',
        builder: (context, state) => const PlanSetupPage(),
      ),
      GoRoute(
        path: '/plan/generated',
        name: 'generated-plan',
        builder: (context, state) => const GeneratedPlanPage(),
      ),
      GoRoute(
        path: '/plan/preview',
        name: 'plan-preview',
        builder: (context, state) => const PlanPreviewPage(),
      ),
      GoRoute(
        path: '/workout/:sessionId',
        name: 'workout',
        builder: (context, state) =>
            WorkoutPage(sessionId: state.pathParameters['sessionId']!),
      ),
      GoRoute(
        path: '/workout-log/:workoutId',
        name: 'workout-log',
        builder: (context, state) =>
            WorkoutPage(workoutId: state.pathParameters['workoutId']!),
      ),
      GoRoute(
        path: '/profile/ai',
        name: 'ai-settings',
        builder: (context, state) => const AiSettingsPage(),
      ),
      GoRoute(
        path: '/profile/templates',
        name: 'templates',
        builder: (context, state) => const TemplateListPage(),
      ),
      GoRoute(
        path: '/profile/templates/import',
        name: 'template-import',
        builder: (context, state) => const TemplateImportPage(),
      ),
      GoRoute(
        path: '/profile/sync',
        name: 'sync',
        builder: (context, state) => const SyncPage(),
      ),
      GoRoute(
        path: '/profile/backup',
        name: 'backup',
        builder: (context, state) => const BackupPage(),
      ),
      GoRoute(
        path: '/profile/edit',
        name: 'profile-edit',
        builder: (context, state) => const ProfileEditPage(),
      ),
    ],
  );
}
