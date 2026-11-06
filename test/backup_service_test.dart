import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:powerlifting_tracker/core/storage/app_paths.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/features/backup/backup_service.dart';
import 'package:powerlifting_tracker/features/profile/user_profile.dart';

void main() {
  test('exports and restores records, settings and attachments', () async {
    final sourceDir = await Directory.systemTemp.createTemp('backup-source');
    final targetDir = await Directory.systemTemp.createTemp('backup-target');
    addTearDown(() => sourceDir.delete(recursive: true));
    addTearDown(() => targetDir.delete(recursive: true));
    final sourcePaths = await AppPaths.create(sourceDir);
    final targetPaths = await AppPaths.create(targetDir);
    final source = await LocalDatabase.openAt(sourcePaths);
    final target = await LocalDatabase.openAt(targetPaths);
    addTearDown(source.close);
    addTearDown(target.close);

    final profile = UserProfile(
      birthDate: DateTime(1992, 5, 2),
      gender: '男',
      heightCm: 181,
      weightKg: 88,
    );
    source.putRecord(
      id: UserProfile.recordId,
      kind: UserProfile.recordKind,
      payload: profile.toJson(),
    );
    source.setSetting('sync_client_token', 'secret-sync-token');
    final attachment = File(p.join(sourcePaths.attachments.path, 'plan.jpg'));
    await attachment.writeAsBytes(
      Uint8List.fromList(utf8.encode('template-image')),
    );

    final service = BackupService(source);
    final backup = await service.createBackupBytes();
    final summary = await service.inspect(backup);

    expect(summary.recordCount, 1);
    expect(summary.attachmentCount, 1);
    expect(summary.sourcePlatform, isNotEmpty);

    await BackupService(target).restoreBytes(backup);
    final restored = UserProfile.fromJson(
      target.getRecord(UserProfile.recordId)!.payload,
    );
    expect(restored.heightCm, 181);
    expect(target.getSetting('sync_client_token'), isNull);
    expect(
      await File(p.join(targetPaths.attachments.path, 'plan.jpg'))
          .readAsString(),
      'template-image',
    );
  });

  test('damaged backup cannot replace current data', () async {
    final directory = await Directory.systemTemp.createTemp('backup-damaged');
    addTearDown(() => directory.delete(recursive: true));
    final paths = await AppPaths.create(directory);
    final database = await LocalDatabase.openAt(paths);
    addTearDown(database.close);
    database.putRecord(
      id: 'profile',
      kind: 'profile',
      payload: {'heightCm': 180},
    );

    await expectLater(
      BackupService(database).restoreBytes(Uint8List.fromList([1, 2, 3, 4, 5])),
      throwsA(anything),
    );

    expect(database.getRecord('profile')!.payload['heightCm'], 180);
  });

  test('keeps only the latest three recovery points', () async {
    final directory = await Directory.systemTemp.createTemp('backup-recovery');
    addTearDown(() => directory.delete(recursive: true));
    final paths = await AppPaths.create(directory);
    final database = await LocalDatabase.openAt(paths);
    addTearDown(database.close);
    final service = BackupService(database);

    for (var index = 0; index < 4; index++) {
      await service.createRecoveryPoint();
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }

    expect(await service.listRecoveryPoints(), hasLength(3));
  });
}
