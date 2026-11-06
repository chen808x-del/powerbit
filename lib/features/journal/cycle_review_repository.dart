import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/storage/local_database.dart';
import 'cycle_review.dart';

final cycleReviewRepositoryProvider = Provider<CycleReviewRepository>((ref) {
  return CycleReviewRepository(ref.watch(databaseProvider));
});

final cycleReviewProvider = FutureProvider.family<CycleReview?, String>((
  ref,
  planId,
) {
  return ref.watch(cycleReviewRepositoryProvider).find(planId);
});

class CycleReviewRepository {
  const CycleReviewRepository(this.database);

  static const recordKind = 'cycle_review';

  final LocalDatabase database;

  Future<CycleReview?> find(String planId) async {
    for (final record in database.listByKind(recordKind)) {
      final review = CycleReview.fromJson(record.payload);
      if (review.planId == planId) return review;
    }
    return null;
  }

  Future<void> save(CycleReview review) async {
    database.putRecord(
      id: const Uuid().v4(),
      kind: recordKind,
      payload: review.toJson(),
    );
  }
}
