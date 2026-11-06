import 'dart:io';

import 'package:flutter/services.dart';

class AppPaths {
  const AppPaths({
    required this.root,
    required this.databaseFile,
    required this.attachments,
    required this.recovery,
  });

  final Directory root;
  final File databaseFile;
  final Directory attachments;
  final Directory recovery;

  static Future<AppPaths> resolveDefault() async {
    final rootPath = await _defaultRootPath();
    return create(Directory(rootPath));
  }

  static Future<AppPaths> create(Directory root) async {
    await root.create(recursive: true);
    final attachments = Directory(
      '${root.path}${Platform.pathSeparator}attachments',
    );
    final recovery = Directory('${root.path}${Platform.pathSeparator}recovery');
    await attachments.create(recursive: true);
    await recovery.create(recursive: true);
    return AppPaths(
      root: root,
      databaseFile: File(
        '${root.path}${Platform.pathSeparator}powerlifting.db',
      ),
      attachments: attachments,
      recovery: recovery,
    );
  }

  static Future<String> _defaultRootPath() async {
    if (Platform.isAndroid) {
      final path = await const MethodChannel(
        'com.personal.powerlifting/storage',
      ).invokeMethod<String>('getDataDirectory');
      if (path == null || path.isEmpty) {
        throw StateError('Android data directory is unavailable');
      }
      return path;
    }

    if (Platform.isWindows) {
      final localAppData = Platform.environment['LOCALAPPDATA'];
      if (localAppData == null || localAppData.isEmpty) {
        throw StateError('LOCALAPPDATA is unavailable');
      }
      return '$localAppData${Platform.pathSeparator}PowerliftingTracker';
    }

    return '${Directory.systemTemp.path}${Platform.pathSeparator}PowerliftingTracker';
  }
}
