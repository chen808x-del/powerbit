import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/features/sync/record_sync_engine.dart';

void main() {
  test('merges a remote-only record', () {
    final local = LocalDatabase.inMemory();
    final remote = LocalDatabase.inMemory();
    addTearDown(local.close);
    addTearDown(remote.close);
    remote.putRecord(
      id: 'profile',
      kind: 'profile',
      payload: {'heightCm': 180},
    );

    final result = const RecordSyncEngine().merge(
      database: local,
      remoteRecords: remote.allRecordsForSync(),
      lastSyncedAt: null,
      remoteDeviceId: 'remote',
    );

    expect(result.conflictsCreated, 0);
    expect(local.getRecord('profile')!.payload['heightCm'], 180);
  });

  test('does not conflict when only one side changed', () {
    final local = LocalDatabase.inMemory();
    final remote = LocalDatabase.inMemory();
    addTearDown(local.close);
    addTearDown(remote.close);
    _putAt(local, 'record', 1, DateTime.utc(2026, 11, 1));
    _putAt(remote, 'record', 2, DateTime.utc(2026, 11, 2));

    final result = const RecordSyncEngine().merge(
      database: local,
      remoteRecords: remote.allRecordsForSync(),
      lastSyncedAt: DateTime.utc(2026, 11, 1, 12),
      remoteDeviceId: 'remote',
    );

    expect(result.conflictsCreated, 0);
    expect(local.getRecord('record')!.payload['value'], 2);
  });

  test('creates a conflict when both sides changed after the last sync', () {
    final local = LocalDatabase.inMemory();
    final remote = LocalDatabase.inMemory();
    addTearDown(local.close);
    addTearDown(remote.close);
    _putAt(local, 'record', 10, DateTime.utc(2026, 11, 2));
    _putAt(remote, 'record', 20, DateTime.utc(2026, 11, 2, 1));

    final result = const RecordSyncEngine().merge(
      database: local,
      remoteRecords: remote.allRecordsForSync(),
      lastSyncedAt: DateTime.utc(2026, 11, 1),
      remoteDeviceId: 'computer',
    );

    expect(result.conflictsCreated, 1);
    expect(local.getRecord('record')!.payload['value'], 10);
    final conflict = local.openConflicts().single;
    expect(conflict.remote.payload['value'], 20);
  });

  test('manual and remote conflict resolution update the local record', () {
    final local = LocalDatabase.inMemory();
    final remote = LocalDatabase.inMemory();
    addTearDown(local.close);
    addTearDown(remote.close);
    _putAt(local, 'record', 10, DateTime.utc(2026, 11, 2));
    _putAt(remote, 'record', 20, DateTime.utc(2026, 11, 2, 1));
    const RecordSyncEngine().merge(
      database: local,
      remoteRecords: remote.allRecordsForSync(),
      lastSyncedAt: DateTime.utc(2026, 11, 1),
      remoteDeviceId: 'computer',
    );
    final actions = SyncConflictActions(local);

    actions.keepRemote(local.openConflicts().single);
    expect(local.getRecord('record')!.payload['value'], 20);
    expect(local.openConflicts(), isEmpty);
  });
}

void _putAt(LocalDatabase database, String id, int value, DateTime updatedAt) {
  database.applyRemoteRecord(
    StoredRecord(
      id: id,
      kind: 'test',
      payload: {'value': value},
      createdAt: DateTime.utc(2026, 10, 1).toIso8601String(),
      updatedAt: updatedAt.toIso8601String(),
      revision: value,
    ),
  );
}
