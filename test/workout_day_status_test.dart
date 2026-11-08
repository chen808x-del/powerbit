import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/features/workout/workout_day_status.dart';
import 'package:powerlifting_tracker/features/workout/workout_log.dart';

void main() {
  final now = DateTime(2026, 11, 8, 15, 0);

  test('past training days read as completed whatever the stored status', () {
    expect(
      workoutDayStatus(_workout(DateTime(2026, 11, 6)), now: now),
      WorkoutDayStatus.completed,
    );
    expect(
      workoutDayStatus(
        _workout(DateTime(2026, 11, 6), status: WorkoutStatus.completed),
        now: now,
      ),
      WorkoutDayStatus.completed,
    );
  });

  test('today follows the completion tick', () {
    expect(
      workoutDayStatus(_workout(now), now: now),
      WorkoutDayStatus.inProgress,
    );
    expect(
      workoutDayStatus(
        _workout(now, status: WorkoutStatus.completed),
        now: now,
      ),
      WorkoutDayStatus.completed,
    );
  });

  test('future records stay not completed', () {
    expect(
      workoutDayStatus(
        _workout(DateTime(2026, 11, 9), status: WorkoutStatus.completed),
        now: now,
      ),
      WorkoutDayStatus.notCompleted,
    );
  });

  test('only today with a planned session can show 完成', () {
    expect(
      workoutCanFinish(_workout(now), hasPlannedSession: true, now: now),
      isTrue,
    );
    expect(
      workoutCanFinish(_workout(now), hasPlannedSession: false, now: now),
      isFalse,
    );
    expect(
      workoutCanFinish(
        _workout(DateTime(2026, 11, 7)),
        hasPlannedSession: true,
        now: now,
      ),
      isFalse,
    );
    expect(
      workoutCanFinish(
        _workout(now, status: WorkoutStatus.completed),
        hasPlannedSession: true,
        now: now,
      ),
      isFalse,
    );
  });
}

WorkoutLog _workout(
  DateTime date, {
  WorkoutStatus status = WorkoutStatus.inProgress,
}) {
  return WorkoutLog(
    id: 'workout-status',
    planId: 'plan',
    sessionId: 'session-status',
    date: date,
    status: status,
    startedAt: date,
    completedAt: status == WorkoutStatus.completed ? date : null,
    exercises: const [],
  );
}
