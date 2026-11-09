import 'workout_log.dart';

/// Status of a training day as the app shows it.
///
/// Time wins over the stored status: anything before today is finished, and
/// anything after today has not happened yet. Only today's record can still be
/// in progress.
enum WorkoutDayStatus { completed, inProgress, notCompleted }

extension WorkoutDayStatusLabel on WorkoutDayStatus {
  String get label => switch (this) {
    WorkoutDayStatus.completed => '已完成',
    WorkoutDayStatus.inProgress => '进行中',
    WorkoutDayStatus.notCompleted => '未完成',
  };
}

DateTime calendarDay(DateTime value) =>
    DateTime(value.year, value.month, value.day);

bool isToday(DateTime value, {DateTime? now}) =>
    calendarDay(value) == calendarDay(now ?? DateTime.now());

WorkoutDayStatus workoutDayStatus(WorkoutLog workout, {DateTime? now}) {
  final today = calendarDay(now ?? DateTime.now());
  final day = calendarDay(workout.date);
  if (day.isBefore(today)) return WorkoutDayStatus.completed;
  if (day.isAfter(today)) return WorkoutDayStatus.notCompleted;
  return workout.status == WorkoutStatus.completed
      ? WorkoutDayStatus.completed
      : WorkoutDayStatus.inProgress;
}

/// Whether a stored workout counts as finished training.
///
/// A record that was created ahead of its date does not count: only finished
/// ticks and days that have already been trained count, so scheduling a future
/// day never inflates progress.
bool isFinishedWorkout(WorkoutLog workout, {DateTime? now}) =>
    workout.status == WorkoutStatus.completed ||
    calendarDay(workout.date).isBefore(calendarDay(now ?? DateTime.now()));

/// Whether every working set of the workout has been completed.
bool allWorkingSetsDone(WorkoutLog workout) {
  final working = [
    for (final exercise in workout.exercises)
      for (final set in exercise.sets)
        if (set.isWorking) set,
  ];
  return working.isNotEmpty &&
      working.every((set) => set.status == SetStatus.completed);
}

/// Whether the workout page offers 完成 instead of 返回.
///
/// Finishing only makes sense for today's planned training day that has not
/// been finished yet; ad-hoc records (no plan session, including a blank
/// rest-day workout) and past/future training are saved with 返回.
bool workoutCanFinish(
  WorkoutLog workout, {
  required bool hasPlannedSession,
  DateTime? now,
}) {
  return hasPlannedSession &&
      isToday(workout.date, now: now) &&
      workout.status != WorkoutStatus.completed;
}

/// Whether set ticks can be toggled on the correction page.
///
/// Past and today's records can be ticked freely; a day that is still ahead
/// only accepts data until its date arrives.
bool workoutCanEditSets(WorkoutLog workout, {DateTime? now}) =>
    !calendarDay(workout.date).isAfter(calendarDay(now ?? DateTime.now()));
