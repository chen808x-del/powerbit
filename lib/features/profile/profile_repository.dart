import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/local_database.dart';
import 'user_profile.dart';

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(ref.watch(databaseProvider));
});

final profileProvider = AsyncNotifierProvider<ProfileController, UserProfile?>(
  ProfileController.new,
);

class ProfileRepository {
  const ProfileRepository(this.database);

  final LocalDatabase database;

  UserProfile? load() {
    final record = database.getRecord(UserProfile.recordId);
    return record == null ? null : UserProfile.fromJson(record.payload);
  }

  void save(UserProfile profile) {
    database.putRecord(
      id: UserProfile.recordId,
      kind: UserProfile.recordKind,
      payload: profile.toJson(),
    );
  }
}

class ProfileController extends AsyncNotifier<UserProfile?> {
  @override
  Future<UserProfile?> build() async {
    return ref.watch(profileRepositoryProvider).load();
  }

  Future<void> save(UserProfile profile) async {
    state = const AsyncLoading();
    try {
      await Future<void>.delayed(Duration.zero);
      ref.read(profileRepositoryProvider).save(profile);
      state = AsyncData(profile);
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }
}
