import 'dart:convert';

import '../../core/storage/local_database.dart';

class SyncMergeResult {
  const SyncMergeResult({
    required this.records,
    required this.conflictsCreated,
  });

  final List<StoredRecord> records;
  final int conflictsCreated;
}

class RecordSyncEngine {
  const RecordSyncEngine();

  SyncMergeResult merge({
    required LocalDatabase database,
    required List<StoredRecord> remoteRecords,
    required DateTime? lastSyncedAt,
    required String remoteDeviceId,
  }) {
    final local = {
      for (final record in database.allRecordsForSync()) record.id: record,
    };
    final remote = {for (final record in remoteRecords) record.id: record};
    var conflicts = 0;

    for (final entry in remote.entries) {
      final current = local[entry.key];
      final incoming = entry.value;
      if (current == null) {
        database.applyRemoteRecord(incoming);
        continue;
      }
      if (_fingerprint(current) == _fingerprint(incoming)) {
        continue;
      }

      final localModified = _modifiedAfter(current, lastSyncedAt);
      final remoteModified = _modifiedAfter(incoming, lastSyncedAt);
      if (localModified && remoteModified) {
        database.saveConflict(
          SyncConflict(
            id: '${entry.key}_$remoteDeviceId',
            recordId: entry.key,
            kind: incoming.kind,
            local: current,
            remote: incoming,
            createdAt: DateTime.now().toUtc().toIso8601String(),
          ),
        );
        conflicts++;
      } else if (remoteModified ||
          DateTime.parse(incoming.updatedAt)
              .isAfter(DateTime.parse(current.updatedAt))) {
        database.applyRemoteRecord(incoming);
      }
    }

    return SyncMergeResult(
      records: database.allRecordsForSync(),
      conflictsCreated: conflicts,
    );
  }

  bool _modifiedAfter(StoredRecord record, DateTime? since) {
    return since == null ||
        DateTime.parse(record.updatedAt).toUtc().isAfter(since.toUtc());
  }

  String _fingerprint(StoredRecord record) {
    final payload = Map<String, dynamic>.from(record.payload)
      ..remove('updatedAt');
    return jsonEncode({
      'kind': record.kind,
      'payload': payload,
      'deletedAt': record.deletedAt,
    });
  }
}

class SyncConflictActions {
  const SyncConflictActions(this.database);

  final LocalDatabase database;

  void keepLocal(SyncConflict conflict) {
    database.applyRemoteRecord(
      StoredRecord(
        id: conflict.recordId,
        kind: conflict.local.kind,
        payload: conflict.local.payload,
        createdAt: conflict.local.createdAt,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
        revision:
            [
              conflict.local.revision,
              conflict.remote.revision,
            ].reduce((a, b) => a > b ? a : b) +
            1,
        deletedAt: conflict.local.deletedAt,
      ),
    );
    database.resolveConflict(conflict.id);
  }

  void keepRemote(SyncConflict conflict) {
    database.applyRemoteRecord(conflict.remote);
    database.resolveConflict(conflict.id);
  }

  void mergeManually(
    SyncConflict conflict, {
    required String kind,
    required Map<String, dynamic> payload,
  }) {
    final now = DateTime.now().toUtc().toIso8601String();
    database.applyRemoteRecord(
      StoredRecord(
        id: conflict.recordId,
        kind: kind,
        payload: payload,
        createdAt: conflict.local.createdAt,
        updatedAt: now,
        revision:
            [
              conflict.local.revision,
              conflict.remote.revision,
            ].reduce((a, b) => a > b ? a : b) +
            1,
        deletedAt: null,
      ),
    );
    database.resolveConflict(conflict.id);
  }
}
