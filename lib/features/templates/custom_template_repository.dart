import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/local_database.dart';
import 'custom_template.dart';

final customTemplateRepositoryProvider = Provider<CustomTemplateRepository>((
  ref,
) {
  return CustomTemplateRepository(ref.watch(databaseProvider));
});

final customTemplatesProvider =
    AsyncNotifierProvider<CustomTemplatesController, List<CustomTemplate>>(
      CustomTemplatesController.new,
    );

class CustomTemplateRepository {
  const CustomTemplateRepository(this.database);

  static const recordKind = 'custom_template';

  final LocalDatabase database;

  List<CustomTemplate> list() {
    return database
        .listByKind(recordKind)
        .map((record) => CustomTemplate.fromJson(record.payload))
        .where((template) => template.confirmed)
        .toList(growable: false);
  }

  CustomTemplate? get(String id) {
    final record = database.getRecord(id);
    return record == null ? null : CustomTemplate.fromJson(record.payload);
  }

  void save(CustomTemplate template) {
    database.putRecord(
      id: template.id,
      kind: recordKind,
      payload: template.toJson(),
    );
  }

  void delete(String id) {
    database.softDelete(id);
  }
}

class CustomTemplatesController extends AsyncNotifier<List<CustomTemplate>> {
  @override
  Future<List<CustomTemplate>> build() async {
    return ref.watch(customTemplateRepositoryProvider).list();
  }

  Future<void> save(CustomTemplate template) async {
    ref.read(customTemplateRepositoryProvider).save(template);
    state = AsyncData(ref.read(customTemplateRepositoryProvider).list());
  }

  Future<void> delete(String id) async {
    ref.read(customTemplateRepositoryProvider).delete(id);
    state = AsyncData(ref.read(customTemplateRepositoryProvider).list());
  }
}
