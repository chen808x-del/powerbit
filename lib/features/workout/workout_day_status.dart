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
