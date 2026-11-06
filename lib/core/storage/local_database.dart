import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart';

import 'app_paths.dart';

final databaseProvider = Provider<LocalDatabase>((ref) {
  throw StateError('databaseProvider must be overridden during app startup');
});

class StoredRecord {
  const StoredRecord({
    required this.id,
    required this.kind,
    required this.payload,
    required this.createdAt,
    required this.updatedAt,
    required this.revision,
    this.deletedAt,
  });

  final String id;
  final String kind;
  final Map<String, dynamic> payload;
  final String createdAt;
  final String updatedAt;
  final int revision;
  final String? deletedAt;

  Map<String, dynamic> toSyncJson() => {
    'id': id,
    'kind': kind,
    'payload': payload,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'revision': revision,
    'deletedAt': deletedAt,
  };

  factory StoredRecord.fromSyncJson(Map<String, dynamic> json) {
    return StoredRecord(
      id: json['id'] as String,
      kind: json['kind'] as String,
      payload: Map<String, dynamic>.from(json['payload'] as Map),
      createdAt: json['createdAt'] as String,
      updatedAt: json['updatedAt'] as String,
      revision: (json['revision'] as num).toInt(),
      deletedAt: json['deletedAt'] as String?,
    );
  }
}

class SyncConflict {
  const SyncConflict({
    required this.id,
    required this.recordId,
    required this.kind,
    required this.local,
    required this.remote,
    required this.createdAt,
  });

  final String id;
  final String recordId;
  final String kind;
  final StoredRecord local;
  final StoredRecord remote;
  final String createdAt;
}

class LocalDatabase {
  LocalDatabase._(this.database, this.paths);

  final Database database;
  final AppPaths paths;

  static const schemaVersion = 2;

  static Future<LocalDatabase> openDefault() async {
    final paths = await AppPaths.resolveDefault();
    return openAt(paths);
  }

  static Future<LocalDatabase> openAt(AppPaths paths) async {
    final db = sqlite3.open(paths.databaseFile.path);
    final store = LocalDatabase._(db, paths);
    await store._migrate();
    return store;
  }

  static LocalDatabase inMemory() {
    final db = sqlite3.openInMemory();
    final tempRoot = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}powerlifting-memory',
    );
    return LocalDatabase._(
      db,
      AppPaths(
        root: tempRoot,
        databaseFile: File(
          '${tempRoot.path}${Platform.pathSeparator}memory.db',
        ),
        attachments: tempRoot,
        recovery: tempRoot,
      ),
    ).._migrateSync();
  }

  Future<void> _migrate() async {
    _migrateSync();
  }

  void _migrateSync() {
    final current = database.userVersion;
    if (current > schemaVersion) {
      throw StateError(
        'Database schema $current is newer than supported $schemaVersion',
      );
    }
    if (current == 0) {
      database.execute('BEGIN IMMEDIATE');
      try {
        database.execute('''
          CREATE TABLE IF NOT EXISTS records (
            id TEXT PRIMARY KEY,
            kind TEXT NOT NULL,
            payload TEXT NOT NULL,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            deleted_at TEXT,
            revision INTEGER NOT NULL DEFAULT 1,
            device_id TEXT NOT NULL DEFAULT ''
          )
        ''');
        database.execute(
          'CREATE INDEX IF NOT EXISTS idx_records_kind ON records(kind)',
        );
        database.execute(
          'CREATE INDEX IF NOT EXISTS idx_records_updated ON records(updated_at)',
        );
        database.execute('''
          CREATE TABLE IF NOT EXISTS app_settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
        database.execute('''
          CREATE TABLE IF NOT EXISTS sync_cursors (
            peer_id TEXT PRIMARY KEY,
            cursor TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
        _createSyncConflictTable();
        database.userVersion = schemaVersion;
        database.execute('COMMIT');
      } catch (_) {
        database.execute('ROLLBACK');
        rethrow;
      }
    }
    if (database.userVersion == 1) {
      database.execute('BEGIN IMMEDIATE');
      try {
        _createSyncConflictTable();
        database.userVersion = schemaVersion;
        database.execute('COMMIT');
      } catch (_) {
        database.execute('ROLLBACK');
        rethrow;
      }
    }
    database.execute('PRAGMA journal_mode=WAL');
    database.execute('PRAGMA foreign_keys=ON');
  }

  void _createSyncConflictTable() {
    database.execute('''
      CREATE TABLE IF NOT EXISTS sync_conflicts (
        id TEXT PRIMARY KEY,
        record_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        local_record TEXT NOT NULL,
        remote_record TEXT NOT NULL,
        created_at TEXT NOT NULL,
        resolved_at TEXT
      )
    ''');
    database.execute(
      'CREATE INDEX IF NOT EXISTS idx_conflicts_open ON sync_conflicts(resolved_at)',
    );
  }

  List<StoredRecord> allRecordsForSync() {
    return database
        .select('SELECT * FROM records ORDER BY updated_at ASC')
        .map(_fromRow)
        .toList(growable: false);
  }

  StoredRecord? getAnyRecord(String id) {
    final rows = database.select('SELECT * FROM records WHERE id = ? LIMIT 1', [
      id,
    ]);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  void applyRemoteRecord(StoredRecord record) {
    database.execute(
      '''
      INSERT INTO records(
        id, kind, payload, created_at, updated_at, deleted_at, revision, device_id
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        kind = excluded.kind,
        payload = excluded.payload,
        created_at = excluded.created_at,
        updated_at = excluded.updated_at,
        deleted_at = excluded.deleted_at,
        revision = excluded.revision,
        device_id = excluded.device_id
      ''',
      [
        record.id,
        record.kind,
        jsonEncode(record.payload),
        record.createdAt,
        record.updatedAt,
        record.deletedAt,
        record.revision,
        '',
      ],
    );
  }

  void saveConflict(SyncConflict conflict) {
    database.execute(
      '''
      INSERT OR REPLACE INTO sync_conflicts(
        id, record_id, kind, local_record, remote_record, created_at
      ) VALUES (?, ?, ?, ?, ?, ?)
      ''',
      [
        conflict.id,
        conflict.recordId,
        conflict.kind,
        jsonEncode(conflict.local.toSyncJson()),
        jsonEncode(conflict.remote.toSyncJson()),
        conflict.createdAt,
      ],
    );
  }

  List<SyncConflict> openConflicts() {
    return database
        .select(
          'SELECT * FROM sync_conflicts WHERE resolved_at IS NULL ORDER BY created_at ASC',
        )
        .map(
          (row) => SyncConflict(
            id: row['id'] as String,
            recordId: row['record_id'] as String,
            kind: row['kind'] as String,
            local: StoredRecord.fromSyncJson(
              jsonDecode(row['local_record'] as String) as Map<String, dynamic>,
            ),
            remote: StoredRecord.fromSyncJson(
              jsonDecode(row['remote_record'] as String)
                  as Map<String, dynamic>,
            ),
            createdAt: row['created_at'] as String,
          ),
        )
        .toList(growable: false);
  }

  void resolveConflict(String id) {
    database.execute('UPDATE sync_conflicts SET resolved_at = ? WHERE id = ?', [
      DateTime.now().toUtc().toIso8601String(),
      id,
    ]);
  }

  Map<String, String> allSettings() {
    return {
      for (final row in database.select('SELECT key, value FROM app_settings'))
        row['key'] as String: row['value'] as String,
    };
  }

  void replaceAllFromBackup({
    required List<StoredRecord> records,
    required Map<String, String> settings,
  }) {
    database.execute('BEGIN IMMEDIATE');
    try {
      database.execute('DELETE FROM records');
      for (final record in records) {
        database.execute(
          '''
          INSERT INTO records(
            id, kind, payload, created_at, updated_at, deleted_at, revision, device_id
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
          ''',
          [
            record.id,
            record.kind,
            jsonEncode(record.payload),
            record.createdAt,
            record.updatedAt,
            record.deletedAt,
            record.revision,
            '',
          ],
        );
      }
      database.execute('DELETE FROM app_settings');
      for (final entry in settings.entries) {
        database.execute(
          'INSERT INTO app_settings(key, value, updated_at) VALUES (?, ?, ?)',
          [entry.key, entry.value, DateTime.now().toUtc().toIso8601String()],
        );
      }
      database.execute('DELETE FROM sync_conflicts');
      database.execute('COMMIT');
    } catch (_) {
      database.execute('ROLLBACK');
      rethrow;
    }
  }

  StoredRecord? getRecord(String id) {
    final rows = database.select(
      'SELECT * FROM records WHERE id = ? AND deleted_at IS NULL LIMIT 1',
      [id],
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  StoredRecord? getSingleByKind(String kind) {
    final rows = database.select(
      '''
      SELECT * FROM records
      WHERE kind = ? AND deleted_at IS NULL
      ORDER BY updated_at DESC
      LIMIT 1
      ''',
      [kind],
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  List<StoredRecord> listByKind(String kind) {
    return database
        .select(
          '''
          SELECT * FROM records
          WHERE kind = ? AND deleted_at IS NULL
          ORDER BY updated_at DESC
          ''',
          [kind],
        )
        .map(_fromRow)
        .toList(growable: false);
  }

  StoredRecord putRecord({
    required String id,
    required String kind,
    required Map<String, dynamic> payload,
    String? deviceId,
  }) {
    final existing = getRecord(id);
    final now = DateTime.now().toUtc().toIso8601String();
    final revision = (existing?.revision ?? 0) + 1;
    database.execute(
      '''
      INSERT INTO records(
        id, kind, payload, created_at, updated_at, revision, device_id
      ) VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        kind = excluded.kind,
        payload = excluded.payload,
        updated_at = excluded.updated_at,
        revision = excluded.revision,
        deleted_at = NULL,
        device_id = excluded.device_id
      ''',
      [
        id,
        kind,
        jsonEncode(payload),
        existing?.createdAt ?? now,
        now,
        revision,
        deviceId ?? '',
      ],
    );
    return getRecord(id)!;
  }

  void softDelete(String id, {String? deviceId}) {
    final existing = getRecord(id);
    if (existing == null) {
      return;
    }
    final now = DateTime.now().toUtc().toIso8601String();
    database.execute(
      '''
      UPDATE records
      SET deleted_at = ?, updated_at = ?, revision = ?, device_id = ?
      WHERE id = ?
      ''',
      [now, now, existing.revision + 1, deviceId ?? '', id],
    );
  }

  String? getSetting(String key) {
    final rows = database.select(
      'SELECT value FROM app_settings WHERE key = ? LIMIT 1',
      [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  void setSetting(String key, String value) {
    database.execute(
      '''
      INSERT INTO app_settings(key, value, updated_at) VALUES (?, ?, ?)
      ON CONFLICT(key) DO UPDATE SET
        value = excluded.value,
        updated_at = excluded.updated_at
      ''',
      [key, value, DateTime.now().toUtc().toIso8601String()],
    );
  }

  void close() {
    database.close();
  }

  StoredRecord _fromRow(Row row) {
    return StoredRecord(
      id: row['id'] as String,
      kind: row['kind'] as String,
      payload: jsonDecode(row['payload'] as String) as Map<String, dynamic>,
      createdAt: row['created_at'] as String,
      updatedAt: row['updated_at'] as String,
      revision: row['revision'] as int,
      deletedAt: row['deleted_at'] as String?,
    );
  }
}
