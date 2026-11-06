import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/features/sync/lan_sync_service.dart';

void main() {
  test('pairs once, synchronizes records and reports conflicts', () async {
    final phoneDb = LocalDatabase.inMemory();
    final computerDb = LocalDatabase.inMemory();
    final phone = LanSyncService(phoneDb, preferredPort: 0);
    final computer = LanSyncService(computerDb, preferredPort: 0);
    addTearDown(() async {
      await phone.dispose();
      phoneDb.close();
    });
    addTearDown(() async {
      await computer.dispose();
      computerDb.close();
    });

    await phone.start();
    await computer.start();
    final code = computer.generatePairingCode();
    final paired = await phone.pairWith(
      endpoint: 'http://127.0.0.1:${computer.port}',
      code: code,
    );
    expect(paired, isTrue);

    phoneDb.putRecord(
      id: 'profile',
      kind: 'profile',
      payload: {'heightCm': 180, 'updatedAt': 'baseline'},
    );
    expect(await phone.syncNow(), isTrue);
    expect(computerDb.getRecord('profile')!.payload['heightCm'], 180);

    await Future<void>.delayed(const Duration(milliseconds: 5));
    phoneDb.putRecord(
      id: 'profile',
      kind: 'profile',
      payload: {'heightCm': 181},
    );
    await Future<void>.delayed(const Duration(milliseconds: 5));
    computerDb.putRecord(
      id: 'profile',
      kind: 'profile',
      payload: {'heightCm': 182},
    );
    await phone.syncNow();

    expect(phoneDb.openConflicts(), isNotEmpty);
    expect(computerDb.openConflicts(), isNotEmpty);
  });

  test('refuses an incorrect pairing code', () async {
    final firstDb = LocalDatabase.inMemory();
    final secondDb = LocalDatabase.inMemory();
    final first = LanSyncService(firstDb, preferredPort: 0);
    final second = LanSyncService(secondDb, preferredPort: 0);
    addTearDown(() async {
      await first.dispose();
      firstDb.close();
    });
    addTearDown(() async {
      await second.dispose();
      secondDb.close();
    });
    await first.start();
    await second.start();
    second.generatePairingCode();

    final paired = await first.pairWith(
      endpoint: 'http://127.0.0.1:${second.port}',
      code: '000000',
    );

    expect(paired, isFalse);
    expect(firstDb.getSetting('sync_client_token'), isNull);
  });
}
