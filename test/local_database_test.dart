import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:powerlifting_tracker/core/storage/app_paths.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/features/profile/user_profile.dart';

void main() {
  test('persists a profile across database close and reopen', () async {
    final temp = await Directory.systemTemp.createTemp('powerlifting-db-test');
    addTearDown(() => temp.delete(recursive: true));
    final paths = await AppPaths.create(temp);
    var database = await LocalDatabase.openAt(paths);
    final profile = UserProfile(
      birthDate: DateTime(1990, 3, 8),
      gender: '女',
      heightCm: 165,
      weightKg: 62.5,
    );

    database.putRecord(
      id: UserProfile.recordId,
      kind: UserProfile.recordKind,
      payload: profile.toJson(),
    );
    expect(File(p.join(temp.path, 'powerlifting.db')).existsSync(), isTrue);
    database.close();

    database = await LocalDatabase.openAt(paths);
    addTearDown(database.close);
    final loaded = UserProfile.fromJson(
      database.getRecord(UserProfile.recordId)!.payload,
    );

    expect(loaded.gender, '女');
    expect(loaded.heightCm, 165);
    expect(loaded.weightKg, 62.5);
    expect(loaded.birthDate, DateTime(1990, 3, 8));
    expect(database.database.userVersion, LocalDatabase.schemaVersion);
  });

  test('record updates preserve creation time and increment revision', () {
    final database = LocalDatabase.inMemory();
    addTearDown(database.close);

    final first = database.putRecord(
      id: 'record-1',
      kind: 'test',
      payload: {'value': 1},
    );
    final second = database.putRecord(
      id: 'record-1',
      kind: 'test',
      payload: {'value': 2},
    );

    expect(second.createdAt, first.createdAt);
    expect(second.revision, 2);
    expect(second.payload['value'], 2);
  });

  test('soft deleted records are hidden from normal queries', () {
    final database = LocalDatabase.inMemory();
    addTearDown(database.close);
    database.putRecord(id: 'record-1', kind: 'test', payload: {'value': 1});

    database.softDelete('record-1');

    expect(database.getRecord('record-1'), isNull);
    expect(database.listByKind('test'), isEmpty);
  });
}
