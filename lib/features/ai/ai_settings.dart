import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/local_database.dart';
import '../../core/storage/secret_store.dart';

class AiSettings {
  const AiSettings({this.endpoint = '', this.model = ''});

  static const recordId = 'ai_settings';
  static const recordKind = 'ai_settings';

  final String endpoint;
  final String model;

  bool get isConfigured =>
      endpoint.trim().isNotEmpty && model.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {'endpoint': endpoint, 'model': model};

  factory AiSettings.fromJson(Map<String, dynamic> json) {
    return AiSettings(
      endpoint: json['endpoint'] as String? ?? '',
      model: json['model'] as String? ?? '',
    );
  }
}

class AiConfigurationState {
  const AiConfigurationState({required this.settings, required this.hasApiKey});

  final AiSettings settings;
  final bool hasApiKey;

  bool get isReady => settings.isConfigured && hasApiKey;
}

final aiSettingsRepositoryProvider = Provider<AiSettingsRepository>((ref) {
  return AiSettingsRepository(ref.watch(databaseProvider));
});

final aiConfigurationProvider =
    AsyncNotifierProvider<AiConfigurationController, AiConfigurationState>(
      AiConfigurationController.new,
    );

class AiSettingsRepository {
  const AiSettingsRepository(this.database);

  final LocalDatabase database;

  AiSettings load() {
    final record = database.getRecord(AiSettings.recordId);
    return record == null
        ? const AiSettings()
        : AiSettings.fromJson(record.payload);
  }

  void save(AiSettings settings) {
    database.putRecord(
      id: AiSettings.recordId,
      kind: AiSettings.recordKind,
      payload: settings.toJson(),
    );
  }
}

class AiConfigurationController extends AsyncNotifier<AiConfigurationState> {
  @override
  Future<AiConfigurationState> build() async {
    final settings = ref.watch(aiSettingsRepositoryProvider).load();
    final key = await ref.watch(secretStoreProvider).loadApiKey();
    return AiConfigurationState(
      settings: settings,
      hasApiKey: key != null && key.isNotEmpty,
    );
  }

  Future<void> save({
    required String endpoint,
    required String model,
    String? apiKey,
  }) async {
    final normalized = AiSettings(
      endpoint: endpoint.trim(),
      model: model.trim(),
    );
    if (normalized.endpoint.isEmpty || normalized.model.isEmpty) {
      throw ArgumentError('服务地址和模型名称不能为空');
    }
    state = const AsyncLoading();
    try {
      ref.read(aiSettingsRepositoryProvider).save(normalized);
      final secretStore = ref.read(secretStoreProvider);
      if (apiKey != null && apiKey.trim().isNotEmpty) {
        await secretStore.saveApiKey(apiKey.trim());
      }
      final currentKey = await secretStore.loadApiKey();
      state = AsyncData(
        AiConfigurationState(
          settings: normalized,
          hasApiKey: currentKey != null && currentKey.isNotEmpty,
        ),
      );
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  Future<void> clearApiKey() async {
    await ref.read(secretStoreProvider).clearApiKey();
    final current = await future;
    state = AsyncData(
      AiConfigurationState(settings: current.settings, hasApiKey: false),
    );
  }

  Future<String?> loadApiKey() => ref.read(secretStoreProvider).loadApiKey();
}
