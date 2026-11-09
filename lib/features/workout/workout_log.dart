import '../plan/training_plan.dart';

enum WorkoutStatus { inProgress, completed, abandoned }

enum SetStatus { pending, completed, skipped }

enum WorkoutFeeling { light, medium, hard }

extension WorkoutFeelingLabel on WorkoutFeeling {
  String get label => switch (this) {
    WorkoutFeeling.light => '轻松',
    WorkoutFeeling.medium => '中等',
    WorkoutFeeling.hard => '累',
  };
}

/// One drop set hanging off a working set.
///
/// Drop sets are edited like a small set of their own but never counted as a
/// working set: they add volume, not set count.
class PerformedDropSet {
  const PerformedDropSet({
    required this.id,
    this.weightKg,
    this.reps,
    this.done = false,
  });

  final String id;
  final double? weightKg;
  final int? reps;
  final bool done;

  bool get hasValues => weightKg != null && reps != null;

  double get volume => (weightKg ?? 0) * (reps ?? 0);

  PerformedDropSet copyWith({double? weightKg, int? reps, bool? done}) {
    return PerformedDropSet(
      id: id,
      weightKg: weightKg ?? this.weightKg,
      reps: reps ?? this.reps,
      done: done ?? this.done,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'weightKg': weightKg,
    'reps': reps,
    'done': done,
  };

  factory PerformedDropSet.fromJson(Map<String, dynamic> json) {
    return PerformedDropSet(
      id: json['id'] as String,
      weightKg: (json['weightKg'] as num?)?.toDouble(),
      reps: (json['reps'] as num?)?.toInt(),
      done: json['done'] as bool? ?? false,
    );
  }
}

class PerformedSet {
  const PerformedSet({
    required this.planned,
    this.actualWeightKg,
    this.actualReps,
    this.actualRpe,
    this.status = SetStatus.pending,
    this.wasAdded = false,
    this.note = '',
    this.isWarmup = false,
    this.dropSets = const [],
  });

  final PlannedSet planned;
  final double? actualWeightKg;
  final int? actualReps;
  final double? actualRpe;
  final SetStatus status;
  final bool wasAdded;
  final String note;

  /// Warm-up sets are logged like a set but never count towards set totals or
  /// volume.
  final bool isWarmup;

  /// Drop sets that belong to this working set.
  final List<PerformedDropSet> dropSets;

  /// Whether this set counts as a working set for set totals and PRs.
  bool get isWorking => !isWarmup;

  /// Volume of this set including its drop sets, ignoring warm-ups.
  double get volume {
    if (isWarmup) return 0;
    final working = isPerformed ? (actualWeightKg ?? 0) * (actualReps ?? 0) : 0;
    return working +
        dropSets
            .where((drop) => drop.hasValues)
            .fold<double>(0, (total, drop) => total + drop.volume);
  }

  /// Whether this set counts as performed training work.
  ///
  /// A set counts when it was explicitly completed, or when the user typed an
  /// actual weight/reps value and left the completion tick untouched. Skipped
  /// and untouched sets never count.
  bool get isPerformed =>
      status == SetStatus.completed ||
      (status == SetStatus.pending &&
          (actualWeightKg != null || actualReps != null));

  PerformedSet copyWith({
    PlannedSet? planned,
    double? actualWeightKg,
    int? actualReps,
    double? actualRpe,
    SetStatus? status,
    bool? wasAdded,
    String? note,
    bool? isWarmup,
    List<PerformedDropSet>? dropSets,
  }) {
    return PerformedSet(
      planned: planned ?? this.planned,
      actualWeightKg: actualWeightKg ?? this.actualWeightKg,
      actualReps: actualReps ?? this.actualReps,
      actualRpe: actualRpe ?? this.actualRpe,
      status: status ?? this.status,
      wasAdded: wasAdded ?? this.wasAdded,
      note: note ?? this.note,
      isWarmup: isWarmup ?? this.isWarmup,
      dropSets: dropSets ?? this.dropSets,
    );
  }

  Map<String, dynamic> toJson() => {
    'planned': planned.toJson(),
    'actualWeightKg': actualWeightKg,
    'actualReps': actualReps,
    'actualRpe': actualRpe,
    'status': status.name,
    'wasAdded': wasAdded,
    'note': note,
    'isWarmup': isWarmup,
    'dropSets': dropSets.map((item) => item.toJson()).toList(),
  };

  factory PerformedSet.fromJson(Map<String, dynamic> json) {
    return PerformedSet(
      planned: PlannedSet.fromJson(json['planned'] as Map<String, dynamic>),
      actualWeightKg: (json['actualWeightKg'] as num?)?.toDouble(),
      actualReps: (json['actualReps'] as num?)?.toInt(),
      actualRpe: (json['actualRpe'] as num?)?.toDouble(),
      status: SetStatus.values.byName(json['status'] as String),
      wasAdded: json['wasAdded'] as bool? ?? false,
      note: json['note'] as String? ?? '',
      isWarmup: json['isWarmup'] as bool? ?? false,
      dropSets: ((json['dropSets'] as List?) ?? const [])
          .map(
            (item) => PerformedDropSet.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
    );
  }
}

class PerformedExercise {
  const PerformedExercise({
    required this.id,
    required this.name,
    required this.type,
    required this.sets,
    this.planned = true,
    this.notes = '',
    this.restSeconds = 180,
  });

  final String id;
  final String name;
  final LiftType type;
  final List<PerformedSet> sets;
  final bool planned;
  final String notes;
  final int restSeconds;

  PerformedExercise copyWith({
    String? name,
    LiftType? type,
    List<PerformedSet>? sets,
    String? notes,
    int? restSeconds,
  }) {
    return PerformedExercise(
      id: id,
      name: name ?? this.name,
      type: type ?? this.type,
      sets: sets ?? this.sets,
      planned: planned,
      notes: notes ?? this.notes,
      restSeconds: restSeconds ?? this.restSeconds,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'sets': sets.map((item) => item.toJson()).toList(),
    'planned': planned,
    'notes': notes,
    'restSeconds': restSeconds,
  };

  factory PerformedExercise.fromJson(Map<String, dynamic> json) {
    return PerformedExercise(
      id: json['id'] as String,
      name: json['name'] as String,
      type: LiftTypeJson.fromString(json['type'] as String? ?? 'accessory'),
      sets: (json['sets'] as List)
          .map((item) => PerformedSet.fromJson(item as Map<String, dynamic>))
          .toList(),
      planned: json['planned'] as bool? ?? true,
      notes: json['notes'] as String? ?? '',
      restSeconds: (json['restSeconds'] as num?)?.toInt() ?? 180,
    );
  }
}

class WorkoutLog {
  const WorkoutLog({
    required this.id,
    required this.planId,
    required this.sessionId,
    required this.date,
    required this.status,
    required this.startedAt,
    required this.exercises,
    this.title = '力量举训练',
    this.elapsedSeconds = 0,
    this.timerRunningSince,
    this.completedAt,
    this.feeling,
    this.comment,
    this.updatedAt,
  });

  final String id;
  final String planId;
  final String sessionId;
  final DateTime date;
  final WorkoutStatus status;
  final DateTime startedAt;
  final DateTime? completedAt;
  final List<PerformedExercise> exercises;
  final String title;
  final int elapsedSeconds;
  final DateTime? timerRunningSince;
  final WorkoutFeeling? feeling;
  final String? comment;
  final DateTime? updatedAt;

  factory WorkoutLog.fromPlanSession({
    required String planId,
    required String planName,
    required PlanSession session,
  }) {
    return WorkoutLog(
      id: 'workout_${session.id}',
      planId: planId,
      sessionId: session.id,
      date: session.date,
      title: planName,
      status: WorkoutStatus.inProgress,
      startedAt: DateTime.now().toUtc(),
      exercises: [
        for (final exercise in session.exercises)
          PerformedExercise(
            id: exercise.id,
            name: exercise.name,
            type: exercise.type,
            notes: exercise.notes,
            sets: [for (final set in exercise.sets) PerformedSet(planned: set)],
          ),
      ],
    );
  }

  WorkoutLog copyWith({
    WorkoutStatus? status,
    DateTime? completedAt,
    List<PerformedExercise>? exercises,
    WorkoutFeeling? feeling,
    String? comment,
    DateTime? updatedAt,
    String? title,
    int? elapsedSeconds,
    DateTime? timerRunningSince,
    bool clearTimerRunningSince = false,
  }) {
    return WorkoutLog(
      id: id,
      planId: planId,
      sessionId: sessionId,
      date: date,
      status: status ?? this.status,
      startedAt: startedAt,
      completedAt: completedAt ?? this.completedAt,
      exercises: exercises ?? this.exercises,
      title: title ?? this.title,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      timerRunningSince: clearTimerRunningSince
          ? null
          : (timerRunningSince ?? this.timerRunningSince),
      feeling: feeling ?? this.feeling,
      comment: comment ?? this.comment,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'planId': planId,
    'sessionId': sessionId,
    'date': date.toIso8601String(),
    'status': status.name,
    'startedAt': startedAt.toIso8601String(),
    'completedAt': completedAt?.toIso8601String(),
    'exercises': exercises.map((item) => item.toJson()).toList(),
    'title': title,
    'elapsedSeconds': elapsedSeconds,
    'timerRunningSince': timerRunningSince?.toIso8601String(),
    'feeling': feeling?.name,
    'comment': comment,
    'updatedAt': updatedAt?.toIso8601String(),
  };

  factory WorkoutLog.fromJson(Map<String, dynamic> json) {
    return WorkoutLog(
      id: json['id'] as String,
      planId: json['planId'] as String,
      sessionId: json['sessionId'] as String,
      date: DateTime.parse(json['date'] as String),
      status: WorkoutStatus.values.byName(json['status'] as String),
      startedAt: DateTime.parse(json['startedAt'] as String),
      completedAt: json['completedAt'] == null
          ? null
          : DateTime.parse(json['completedAt'] as String),
      exercises: (json['exercises'] as List)
          .map(
            (item) => PerformedExercise.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
      title: json['title'] as String? ?? '力量举训练',
      elapsedSeconds: (json['elapsedSeconds'] as num?)?.toInt() ?? 0,
      timerRunningSince: json['timerRunningSince'] == null
          ? null
          : DateTime.parse(json['timerRunningSince'] as String),
      feeling: json['feeling'] == null
          ? null
          : WorkoutFeeling.values.byName(json['feeling'] as String),
      comment: json['comment'] as String?,
      updatedAt: json['updatedAt'] == null
          ? null
          : DateTime.parse(json['updatedAt'] as String),
    );
  }

  Duration elapsedAt(DateTime now) {
    final base = Duration(seconds: elapsedSeconds);
    final runningSince = timerRunningSince;
    if (runningSince == null) return base;
    final active = now.toUtc().difference(runningSince.toUtc());
    return base + (active.isNegative ? Duration.zero : active);
  }

  WorkoutLog startTimer(DateTime now) {
    if (timerRunningSince != null) return this;
    return copyWith(timerRunningSince: now.toUtc());
  }

  WorkoutLog pauseTimer(DateTime now) {
    if (timerRunningSince == null) return this;
    final elapsed = elapsedAt(now).inSeconds;
    return copyWith(elapsedSeconds: elapsed, clearTimerRunningSince: true);
  }
}
