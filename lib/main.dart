import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/storage/local_database.dart';
import 'features/backup/backup_service.dart';
import 'features/sync/lan_sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final database = await LocalDatabase.openDefault();
    final backupService = BackupService(database);
    try {
      await backupService.createRecoveryPoint();
    } on Object {
      // A recovery point must not block the offline application from opening.
    }
    final syncService = LanSyncService(database);
    await syncService.start();
    runApp(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          backupServiceProvider.overrideWithValue(backupService),
          lanSyncServiceProvider.overrideWithValue(syncService),
        ],
        child: const PowerliftingApp(),
      ),
    );
  } catch (error) {
    runApp(_StartupErrorApp(error: error));
  }
}

class _StartupErrorApp extends StatelessWidget {
  const _StartupErrorApp({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('本地数据初始化失败\n$error', textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}
