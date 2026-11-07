import 'plan_models.dart';

enum TrainingPlanStatus { pending, active, paused, completed, replaced }

enum MissedSessionAction { makeup, shift, skip }

enum LiftType { squat, bench, deadlift, accessory }

extension LiftTypeJson on LiftType {
  static LiftType fromString(String value) {
    return LiftType.values.firstWhere(
      (item) => item.name == value,
      orElse: () => LiftType.accessory,
    );
  }

  String get label => switch (this) {
    LiftType.squat => '深蹲',
    LiftType.bench => '卧推',
    LiftType.deadlift => '硬拉',
    LiftType.accessory => '辅助',
  };
}

class PlannedSet {
  const PlannedSet({
    required this.weightKg,
    required this.reps,
    required this.rpe,
  });

  final double weightKg;
  final int reps;
  final double rpe;

  Map<String, dynamic> toJson() => {
    'weightKg': weightKg,
    'reps': reps,
    'rpe': rpe,
  };

  factory PlannedSet.fromJson(Map<String, dynamic> json) {
    return PlannedSet(
      weightKg: (json['weightKg'] as num).toDouble(),
      reps: (json['reps'] as num).toInt(),
      rpe: (json['rpe'] as num).toDouble(),
    );
  }
}

class PlanExercise {
  const PlanExercise({
    required this.id,
    required this.name,
    required this.type,
    required this.sets,
    this.notes = '',
  });

  final String id;
  final String name;
  final LiftType type;
  final List<PlannedSet> sets;
  final String notes;

  PlanExercise copyWith({
    String? name,
    LiftType? type,
    List<PlannedSet>? sets,
    String? notes,
  }) {
    return PlanExercise(
      id: id,
      name: name ?? this.name,
      type: type ?? this.type,
      sets: sets ?? this.sets,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'sets': sets.map((item) => item.toJson()).toList(),
    'notes': notes,
  };

  factory PlanExercise.fromJson(Map<String, dynamic> json) {
    return PlanExercise(
      id: json['id'] as String,
      name: json['name'] as String,
      type: LiftTypeJson.fromString(json['type'] as String? ?? 'accessory'),
      sets: (json['sets'] as List)
          .map((item) => PlannedSet.fromJson(item as Map<String, dynamic>))
          .toList(),
      notes: json['notes'] as String? ?? '',
    );
  }
}

class PlanSession {
  const PlanSession({
    required this.id,
    required this.week,
    required this.date,
    required this.isDeload,
    required this.exercises,
    this.phase = '',
    this.isLocked = false,
    this.isSkipped = false,
    this.isMakeupPending = false,
  });

  final String id;
  final int week;
  final DateTime date;
  final bool isDeload;
  final List<PlanExercise> exercises;
  final String phase;
  final bool isLocked;
  final bool isSkipped;
  final bool isMakeupPending;

  PlanSession copyWith({
    DateTime? date,
    List<PlanExercise>? exercises,
    String? phase,
    bool? isLocked,
    bool? isSkipped,
    bool? isMakeupPending,
  }) {
    return PlanSession(
      id: id,
      week: week,
      date: date ?? this.date,
      isDeload: isDeload,
      exercises: exercises ?? this.exercises,
      phase: phase ?? this.phase,
      isLocked: isLocked ?? this.isLocked,
      isSkipped: isSkipped ?? this.isSkipped,
      isMakeupPending: isMakeupPending ?? this.isMakeupPending,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'week': week,
    'date': date.toIso8601String(),
    'isDeload': isDeload,
    'exercises': exercises.map((item) => item.toJson()).toList(),
    'phase': phase,
    'isLocked': isLocked,
    'isSkipped': isSkipped,
    'isMakeupPending': isMakeupPending,
  };

  factory PlanSession.fromJson(Map<String, dynamic> json) {
    return PlanSession(
      id: json['id'] as String,
      week: (json['week'] as num).toInt(),
      date: DateTime.parse(json['date'] as String),
      isDeload: json['isDeload'] as bool,
      exercises: (json['exercises'] as List)
          .map((item) => PlanExercise.fromJson(item as Map<String, dynamic>))
          .toList(),
      phase: json['phase'] as String? ?? '',
      isLocked: json['isLocked'] as bool? ?? false,
      isSkipped: json['isSkipped'] as bool? ?? false,
      isMakeupPending: json['isMakeupPending'] as bool? ?? false,
    );
  }
}

class TrainingPlan {
  const TrainingPlan({
    required this.id,
    required this.name,
    required this.status,
    required this.weeks,
    required this.startDate,
    required this.scheduleMode,
    required this.trainingDaysPerWeek,
    required this.trainingWeekdays,
    required this.deloadEvery,
    required this.sessions,
    required this.cycleSummary,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final TrainingPlanStatus status;
  final int weeks;
  final DateTime startDate;
  final PlanScheduleMode scheduleMode;
  final int trainingDaysPerWeek;
  final Set<int> trainingWeekdays;
  final int? deloadEvery;
  final List<PlanSession> sessions;
  final String cycleSummary;
  final DateTime createdAt;
  final DateTime updatedAt;

  PlanSession? sessionOn(DateTime day) {
    final target = DateTime(day.year, day.month, day.day);
    for (final session in sessions) {
      final date = DateTime(
        session.date.year,
        session.date.month,
        session.date.day,
      );
      if (date == target) return session;
    }
    return null;
  }

  TrainingPlan copyWith({
    String? name,
    TrainingPlanStatus? status,
    List<PlanSession>? sessions,
    String? cycleSummary,
    DateTime? updatedAt,
  }) {
    return TrainingPlan(
      id: id,
      name: name ?? this.name,
      status: status ?? this.status,
      weeks: weeks,
      startDate: startDate,
      scheduleMode: scheduleMode,
      trainingDaysPerWeek: trainingDaysPerWeek,
      trainingWeekdays: trainingWeekdays,
      deloadEvery: deloadEvery,
      sessions: sessions ?? this.sessions,
      cycleSummary: cycleSummary ?? this.cycleSummary,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'status': status.name,
    'weeks': weeks,
    'startDate': startDate.toIso8601String(),
    'scheduleMode': scheduleMode.name,
    'trainingDaysPerWeek': trainingDaysPerWeek,
    'trainingWeekdays': trainingWeekdays.toList(),
    'deloadEvery': deloadEvery,
    'sessions': sessions.map((item) => item.toJson()).toList(),
    'cycleSummary': cycleSummary,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory TrainingPlan.fromJson(Map<String, dynamic> json) {
    return TrainingPlan(
      id: json['id'] as String,
      name: json['name'] as String,
      status: TrainingPlanStatus.values.byName(json['status'] as String),
      weeks: (json['weeks'] as num).toInt(),
      startDate: DateTime.parse(json['startDate'] as String),
      scheduleMode: PlanScheduleMode.values.byName(
        json['scheduleMode'] as String,
      ),
      trainingDaysPerWeek: (json['trainingDaysPerWeek'] as num).toInt(),
      trainingWeekdays: Set<int>.from(json['trainingWeekdays'] as List),
      deloadEvery: (json['deloadEvery'] as num?)?.toInt(),
      sessions: (json['sessions'] as List)
          .map((item) => PlanSession.fromJson(item as Map<String, dynamic>))
          .toList(),
      cycleSummary: json['cycleSummary'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }
}
