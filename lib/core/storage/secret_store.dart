import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final secretStoreProvider = Provider<SecretStore>((ref) {
  return const PlatformSecretStore();
});

abstract interface class SecretStore {
  Future<void> saveApiKey(String value);
  Future<String?> loadApiKey();
  Future<void> clearApiKey();
}

class PlatformSecretStore implements SecretStore {
  const PlatformSecretStore();

  static const _channel = MethodChannel('com.personal.powerlifting/secrets');

  @override
  Future<void> saveApiKey(String value) async {
    await _channel.invokeMethod<void>('saveApiKey', value);
  }

  @override
  Future<String?> loadApiKey() {
    return _channel.invokeMethod<String>('loadApiKey');
  }

  @override
  Future<void> clearApiKey() async {
    await _channel.invokeMethod<void>('clearApiKey');
  }
}

class MemorySecretStore implements SecretStore {
  String? value;

  @override
  Future<void> clearApiKey() async {
    value = null;
  }

  @override
  Future<String?> loadApiKey() async => value;

  @override
  Future<void> saveApiKey(String value) async {
    this.value = value;
  }
}
