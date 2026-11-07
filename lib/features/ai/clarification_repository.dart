import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/local_database.dart';

final clarificationRepositoryProvider = Provider<ClarificationRepository>((
  ref,
) {
  return ClarificationRepository(ref.watch(databaseProvider));
});

class ClarificationRepository {
  const ClarificationRepository(this.database);

  static const templateDraftId = 'template_import_draft';
  static const templateDraftKind = 'template_import_draft';
  static const planRevisionDraftId = 'plan_revision_draft';
  static const planRevisionDraftKind = 'plan_revision_draft';
  static const planRevisionResultId = 'plan_revision_background_result';
  static const planRevisionResultKind = 'plan_revision_background_result';

  final LocalDatabase database;

  Map<String, dynamic>? load(String id) {
    return database.getRecord(id)?.payload;
  }

  void save({
    required String id,
    required String kind,
    required Map<String, dynamic> payload,
  }) {
    database.putRecord(id: id, kind: kind, payload: payload);
  }

  void clear(String id) {
    database.softDelete(id);
  }
}
