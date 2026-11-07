import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/storage/local_database.dart';

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(ref.watch(databaseProvider));
});

class BackupSummary {
  const BackupSummary({
    required this.createdAt,
    required this.recordCount,
    required this.attachmentCount,
    required this.sourcePlatform,
  });

  final DateTime createdAt;
  final int recordCount;
  final int attachmentCount;
  final String sourcePlatform;
}

class RecoveryPoint {
  const RecoveryPoint({
    required this.file,
    required this.createdAt,
    required this.size,
  });

  final File file;
  final DateTime createdAt;
  final int size;
}

class BackupService {
  const BackupService(this.database);

  static const schemaVersion = 1;
  static const appVersion = '1.0.10';
  static const manifestName = 'manifest.json';
  static const dataName = 'data.json';
  static const attachmentPrefix = 'attachments/';

  final LocalDatabase database;

  Future<Uint8List> createBackupBytes() async {
    final createdAt = DateTime.now().toUtc();
    final records = database.allRecordsForSync();
    final settings = Map<String, String>.from(database.allSettings())
      ..remove('sync_client_token')
      ..remove('sync_trusted_tokens')
      ..removeWhere((key, value) => key.startsWith('sync_peer_last_'));
    final attachmentFiles = await _attachmentFiles();
    final checksums = <String, String>{};
    final archive = Archive();

    final dataBytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'schemaVersion': schemaVersion,
          'createdAt': createdAt.toIso8601String(),
          'records': records.map((record) => record.toSyncJson()).toList(),
          'settings': settings,
        }),
      ),
    );
    checksums[dataName] = _hash(dataBytes);
    archive.add(ArchiveFile.bytes(dataName, dataBytes));

    for (final file in attachmentFiles) {
      final relative = p
          .relative(file.path, from: database.paths.attachments.path)
          .replaceAll('\\', '/');
      final name = '$attachmentPrefix$relative';
      final bytes = await file.readAsBytes();
      checksums[name] = _hash(bytes);
      archive.add(ArchiveFile.bytes(name, bytes));
    }

    archive.add(
      ArchiveFile.string(
        manifestName,
        const JsonEncoder.withIndent('  ').convert({
          'format': 'powerlifting-tracker-backup',
          'schemaVersion': schemaVersion,
          'appVersion': appVersion,
          'createdAt': createdAt.toIso8601String(),
          'sourcePlatform': Platform.isAndroid ? 'android' : 'windows',
          'recordCount': records.length,
          'attachmentCount': attachmentFiles.length,
          'checksums': checksums,
        }),
      ),
    );
    return Uint8List.fromList(
      ZipEncoder().encodeBytes(archive, level: DeflateLevel.bestCompression),
    );
  }

  Future<File> exportTo(File file) async {
    final bytes = await createBackupBytes();
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp-${const Uuid().v4()}');
    await temp.writeAsBytes(bytes, flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    return temp.rename(file.path);
  }

  Future<BackupSummary> inspect(Uint8List bytes) async {
    final decoded = _decodeAndValidate(bytes);
    final manifest =
        jsonDecode(utf8.decode(decoded.manifest)) as Map<String, dynamic>;
    return BackupSummary(
      createdAt: DateTime.parse(manifest['createdAt'] as String),
      recordCount: (manifest['recordCount'] as num).toInt(),
      attachmentCount: (manifest['attachmentCount'] as num).toInt(),
      sourcePlatform: manifest['sourcePlatform'] as String,
    );
  }

  Future<void> restoreFrom(File file) async {
    await restoreBytes(await file.readAsBytes());
  }

  Future<void> restoreBytes(Uint8List bytes) async {
    await createRecoveryPoint();
    final decoded = _decodeAndValidate(bytes);
    final data = jsonDecode(utf8.decode(decoded.data)) as Map<String, dynamic>;
    final records = (data['records'] as List)
        .map((item) => StoredRecord.fromSyncJson(item as Map<String, dynamic>))
        .toList();
    final settings =
        Map<String, String>.from(data['settings'] as Map? ?? const {})
          ..removeWhere(
            (key, value) =>
                key == 'sync_client_token' ||
                key == 'sync_trusted_tokens' ||
                key.startsWith('sync_peer_last_'),
          );
    final restoreId = const Uuid().v4();
    final staging = Directory(
      p.join(database.paths.root.path, '.restore-stage-$restoreId'),
    );
    final stagedAttachments = Directory(p.join(staging.path, 'attachments'));
    await stagedAttachments.create(recursive: true);

    try {
      for (final entry in decoded.archive.files.where(
        (entry) => entry.isFile && entry.name.startsWith(attachmentPrefix),
      )) {
        final relative = entry.name.substring(attachmentPrefix.length);
        if (!_isSafeRelativePath(relative)) {
          throw const FormatException('备份中包含不安全的附件路径');
        }
        final destination = File(
          p.joinAll([stagedAttachments.path, ...relative.split('/')]),
        );
        await destination.parent.create(recursive: true);
        await destination.writeAsBytes(entry.readBytes()!, flush: true);
      }

      final oldAttachments = Directory(
        p.join(database.paths.root.path, '.old-attachments-$restoreId'),
      );
      final currentAttachments = database.paths.attachments;
      if (await currentAttachments.exists()) {
        await currentAttachments.rename(oldAttachments.path);
      }
      try {
        await stagedAttachments.rename(currentAttachments.path);
        database.replaceAllFromBackup(records: records, settings: settings);
      } catch (_) {
        if (await currentAttachments.exists()) {
          await currentAttachments.delete(recursive: true);
        }
        if (await oldAttachments.exists()) {
          await oldAttachments.rename(currentAttachments.path);
        }
        rethrow;
      }
      if (await oldAttachments.exists()) {
        await oldAttachments.delete(recursive: true);
      }
    } finally {
      if (await staging.exists()) {
        await staging.delete(recursive: true);
      }
    }
  }

  Future<File> createRecoveryPoint() async {
    final timestamp = DateFormat('yyyyMMdd_HHmmss_SSS').format(DateTime.now());
    final file = File(
      p.join(database.paths.recovery.path, 'recovery_$timestamp.zip'),
    );
    await exportTo(file);
    await pruneRecoveryPoints(keep: 3);
    return file;
  }

  Future<List<RecoveryPoint>> listRecoveryPoints() async {
    if (!await database.paths.recovery.exists()) return const [];
    final entities = await database.paths.recovery.list().toList();
    final files = entities
        .whereType<File>()
        .where((file) => file.path.endsWith('.zip'))
        .toList();
    final points = <RecoveryPoint>[];
    for (final file in files) {
      final stat = await file.stat();
      points.add(
        RecoveryPoint(file: file, createdAt: stat.modified, size: stat.size),
      );
    }
    points.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return points;
  }

  Future<void> pruneRecoveryPoints({int keep = 3}) async {
    final points = await listRecoveryPoints();
    for (final point in points.skip(keep)) {
      if (p.isWithin(database.paths.recovery.path, point.file.path)) {
        await point.file.delete();
      }
    }
  }

  Future<List<File>> _attachmentFiles() async {
    if (!await database.paths.attachments.exists()) return const [];
    final entities = await database.paths.attachments
        .list(recursive: true, followLinks: false)
        .toList();
    return entities.whereType<File>().toList();
  }

  _DecodedBackup _decodeAndValidate(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(
      bytes,
      verify: true,
      throwOnError: true,
    );
    final manifestFile = archive.findFile(manifestName);
    final dataFile = archive.findFile(dataName);
    if (manifestFile == null || dataFile == null) {
      throw const FormatException('备份缺少清单或数据文件');
    }
    final manifestBytes = manifestFile.readBytes()!;
    final dataBytes = dataFile.readBytes()!;
    final manifest =
        jsonDecode(utf8.decode(manifestBytes)) as Map<String, dynamic>;
    if (manifest['format'] != 'powerlifting-tracker-backup') {
      throw const FormatException('不是本应用的备份文件');
    }
    if ((manifest['schemaVersion'] as num).toInt() != schemaVersion) {
      throw const FormatException('备份版本不兼容');
    }
    final checksums = Map<String, String>.from(
      manifest['checksums'] as Map? ?? const {},
    );
    if (checksums[dataName] != _hash(dataBytes)) {
      throw const FormatException('备份数据校验失败');
    }
    for (final entry in archive.files.where(
      (entry) => entry.isFile && entry.name.startsWith(attachmentPrefix),
    )) {
      if (checksums[entry.name] != _hash(entry.readBytes()!)) {
        throw FormatException('附件校验失败：${entry.name}');
      }
    }
    return _DecodedBackup(
      archive: archive,
      manifest: manifestBytes,
      data: dataBytes,
    );
  }

  bool _isSafeRelativePath(String path) {
    if (path.isEmpty || path.startsWith('/') || path.contains('\\')) {
      return false;
    }
    return path
        .split('/')
        .every(
          (segment) => segment.isNotEmpty && segment != '.' && segment != '..',
        );
  }

  String _hash(List<int> bytes) => sha256.convert(bytes).toString();
}

class _DecodedBackup {
  const _DecodedBackup({
    required this.archive,
    required this.manifest,
    required this.data,
  });

  final Archive archive;
  final Uint8List manifest;
  final Uint8List data;
}
