import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';

void main() {
  const generator = PlanScheduleGenerator();

  test('weekday mode generates selected weekdays and deload weeks', () {
    final sessions = generator.generate(
      startDate: DateTime(2026, 11, 2),
      mode: PlanScheduleMode.weekdays,
      weeks: 4,
      trainingDaysPerWeek: 3,
      weekdays: {1, 3, 5},
      deloadEvery: 2,
    );

    expect(sessions, hasLength(12));
    expect(sessions.first.date, DateTime(2026, 11, 2));
    expect(sessions.last.date, DateTime(2026, 11, 27));
    expect(
      sessions
          .where((session) => session.isDeload)
          .map((session) => session.week),
      {2, 4},
    );
  });

  test('interval mode ignores weekdays and spaces sessions predictably', () {
    final sessions = generator.generate(
      startDate: DateTime(2026, 11, 6),
      mode: PlanScheduleMode.interval,
      weeks: 4,
      trainingDaysPerWeek: 3,
      weekdays: {},
      deloadEvery: null,
    );

    expect(sessions, hasLength(12));
    expect(sessions.take(3).map((session) => session.date), [
      DateTime(2026, 11, 6),
      DateTime(2026, 11, 8),
      DateTime(2026, 11, 10),
    ]);
    expect(sessions.where((session) => session.isDeload), isEmpty);
  });

  test('weekday mode keeps a fixed number of sessions per plan week', () {
    final sessions = generator.generate(
      startDate: DateTime(2026, 11, 4),
      mode: PlanScheduleMode.weekdays,
      weeks: 4,
      trainingDaysPerWeek: 3,
      weekdays: {1, 3, 5},
    );

    final firstWeek = sessions.where((session) => session.week == 1);
    expect(firstWeek.map((session) => session.date), [
      DateTime(2026, 11, 4),
      DateTime(2026, 11, 6),
      DateTime(2026, 11, 9),
    ]);
  });

  test('rejects mismatched day count and invalid ranges', () {
    expect(
      () => generator.generate(
        startDate: DateTime(2026, 11, 2),
        mode: PlanScheduleMode.weekdays,
        weeks: 4,
        trainingDaysPerWeek: 3,
        weekdays: {1, 3},
      ),
      throwsArgumentError,
    );
    expect(
      () => generator.generate(
        startDate: DateTime(2026, 11, 2),
        mode: PlanScheduleMode.interval,
        weeks: 2,
        trainingDaysPerWeek: 3,
        weekdays: {},
      ),
      throwsArgumentError,
    );
  });
}
