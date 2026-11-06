import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final filePickerServiceProvider = Provider<FilePickerService>((ref) {
  return const FilePickerService();
});

class FilePickerService {
  const FilePickerService();

  static const _channel = MethodChannel('com.personal.powerlifting/files');

  Future<String?> pickImage() {
    return _channel.invokeMethod<String>('pickImage');
  }

  Future<String?> pickBackup() {
    return _channel.invokeMethod<String>('pickBackup');
  }

  Future<String?> saveBackup({
    required String fileName,
    required Uint8List bytes,
  }) {
    return _channel.invokeMethod<String>('saveBackup', {
      'fileName': fileName,
      'bytes': bytes,
    });
  }
}
