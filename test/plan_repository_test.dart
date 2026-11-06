import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/app_paths.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/plan_repository.dart';

void main() {
  test('plan draft survives repository and database reopen', () async {
    final temp = await Directory.systemTemp.createTemp('plan-draft-test');
    addTearDown(() => temp.delete(recursive: true));
    final paths = await AppPaths.create(temp);
    var database = await LocalDatabase.openAt(paths);
    var repository = PlanRepository(database);
    final draft = PlanDraft(
      cycles: {'强化期', 'Peaking'},
      weeks: 10,
      trainingDaysPerWeek: 4,
      trainingWeekdays: {1, 2, 4, 6},
      scheduleMode: PlanScheduleMode.interval,
      startDate: DateTime(2026, 12, 10),
    );
    repository.saveDraft(draft);
    expect(repository.loadDraft()!.weeks, 10);
    database.close();

    database = await LocalDatabase.openAt(paths);
    repository = PlanRepository(database);
    addTearDown(database.close);
    final restored = repository.loadDraft()!;

    expect(restored.cycles, {'强化期', 'Peaking'});
    expect(restored.weeks, 10);
    expect(restored.scheduleMode, PlanScheduleMode.interval);
    expect(restored.startDate, DateTime(2026, 12, 10));
  });
}
