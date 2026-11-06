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

class PerformedSet {
  const PerformedSet({
    required this.planned,
    this.actualWeightKg,
    this.actualReps,
    this.actualRpe,
    this.status = SetStatus.pending,
    this.wasAdded = false,
  });

  final PlannedSet planned;
  final double? actualWeightKg;
  final int? actualReps;
  final double? actualRpe;
  final SetStatus status;
  final bool wasAdded;

  PerformedSet copyWith({
    PlannedSet? planned,
    double? actualWeightKg,
    int? actualReps,
    double? actualRpe,
    SetStatus? status,
    bool? wasAdded,
  }) {
    return PerformedSet(
      planned: planned ?? this.planned,
      actualWeightKg: actualWeightKg ?? this.actualWeightKg,
      actualReps: actualReps ?? this.actualReps,
      actualRpe: actualRpe ?? this.actualRpe,
      status: status ?? this.status,
      wasAdded: wasAdded ?? this.wasAdded,
    );
  }

  Map<String, dynamic> toJson() => {
    'planned': planned.toJson(),
    'actualWeightKg': actualWeightKg,
    'actualReps': actualReps,
    'actualRpe': actualRpe,
    'status': status.name,
    'wasAdded': wasAdded,
  };

  factory PerformedSet.fromJson(Map<String, dynamic> json) {
    return PerformedSet(
      planned: PlannedSet.fromJson(json['planned'] as Map<String, dynamic>),
      actualWeightKg: (json['actualWeightKg'] as num?)?.toDouble(),
      actualReps: (json['actualReps'] as num?)?.toInt(),
      actualRpe: (json['actualRpe'] as num?)?.toDouble(),
      status: SetStatus.values.byName(json['status'] as String),
      wasAdded: json['wasAdded'] as bool? ?? false,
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
  });

  final String id;
  final String name;
  final LiftType type;
  final List<PerformedSet> sets;
  final bool planned;
  final String notes;

  PerformedExercise copyWith({
    String? name,
    List<PerformedSet>? sets,
    String? notes,
  }) {
    return PerformedExercise(
      id: id,
      name: name ?? this.name,
      type: type,
      sets: sets ?? this.sets,
      planned: planned,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'sets': sets.map((item) => item.toJson()).toList(),
    'planned': planned,
    'notes': notes,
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
  final WorkoutFeeling? feeling;
  final String? comment;
  final DateTime? updatedAt;

  factory WorkoutLog.fromPlanSession({
    required String planId,
    required PlanSession session,
  }) {
    return WorkoutLog(
      id: 'workout_${session.id}',
      planId: planId,
      sessionId: session.id,
      date: session.date,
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
      feeling: json['feeling'] == null
          ? null
          : WorkoutFeeling.values.byName(json['feeling'] as String),
      comment: json['comment'] as String?,
      updatedAt: json['updatedAt'] == null
          ? null
          : DateTime.parse(json['updatedAt'] as String),
    );
  }
}
