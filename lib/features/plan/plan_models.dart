enum PlanScheduleMode { weekdays, interval }

extension PlanScheduleModeLabel on PlanScheduleMode {
  String get label => switch (this) {
    PlanScheduleMode.weekdays => '星期模式',
    PlanScheduleMode.interval => '无视星期模式',
  };
}

class LiftResult {
  const LiftResult({
    required this.style,
    required this.weightKg,
    required this.reps,
    required this.rpe,
  });

  final String style;
  final double weightKg;
  final int reps;
  final double rpe;

  Map<String, dynamic> toJson() => {
    'style': style,
    'weightKg': weightKg,
    'reps': reps,
    'rpe': rpe,
  };

  factory LiftResult.fromJson(Map<String, dynamic> json) {
    return LiftResult(
      style: json['style'] as String,
      weightKg: (json['weightKg'] as num).toDouble(),
      reps: (json['reps'] as num).toInt(),
      rpe: (json['rpe'] as num).toDouble(),
    );
  }
}

class InjuryInfo {
  const InjuryInfo({required this.area, required this.description});

  final String area;
  final String description;

  Map<String, dynamic> toJson() => {'area': area, 'description': description};

  factory InjuryInfo.fromJson(Map<String, dynamic> json) {
    return InjuryInfo(
      area: json['area'] as String,
      description: json['description'] as String,
    );
  }
}

class PlanDraft {
  PlanDraft({
    this.cycles = const {'储备期'},
    this.includeRegression = false,
    this.weeks = 8,
    this.deloadEvery = 4,
    LiftResult? squat,
    LiftResult? bench,
    LiftResult? deadlift,
    this.squatStickingPoint = '无',
    this.benchStickingPoint = '无',
    this.deadliftStickingPoint = '无',
    this.stickingPointDetails = const {},
    this.injuries = const [],
    this.stoppedTraining = false,
    this.stopTrainingDuration,
    this.recentInjury = false,
    this.recentInjuryTime,
    this.recentInjuryFeeling,
    this.recentInjuryDescription,
    this.competedRecently = false,
    this.trainingDaysPerWeek = 3,
    this.trainingWeekdays = const {1, 3, 5},
    this.sessionMinutes = 60,
    this.sleep = '7到7.5小时',
    this.stress = '中',
    PlanScheduleMode? scheduleMode,
    DateTime? startDate,
    this.templateName = '531',
    this.templateExplanationConfirmed = false,
  }) : squat =
           squat ??
           const LiftResult(style: '低杆', weightKg: 100, reps: 5, rpe: 8),
       bench =
           bench ??
           const LiftResult(style: '宽握', weightKg: 70, reps: 5, rpe: 8),
       deadlift =
           deadlift ??
           const LiftResult(style: '传统', weightKg: 120, reps: 5, rpe: 8),
       scheduleMode = scheduleMode ?? PlanScheduleMode.weekdays,
       startDate =
           startDate ?? dateOnly(DateTime.now().add(const Duration(days: 1)));

  static const recordId = 'current';
  static const recordKind = 'plan_draft';

  final Set<String> cycles;
  final bool includeRegression;
  final int weeks;
  final int? deloadEvery;
  final LiftResult squat;
  final LiftResult bench;
  final LiftResult deadlift;
  final String squatStickingPoint;
  final String benchStickingPoint;
  final String deadliftStickingPoint;
  final Map<String, String> stickingPointDetails;
  final List<InjuryInfo> injuries;
  final bool stoppedTraining;
  final String? stopTrainingDuration;
  final bool recentInjury;
  final String? recentInjuryTime;
  final String? recentInjuryFeeling;
  final String? recentInjuryDescription;
  final bool competedRecently;
  final int trainingDaysPerWeek;
  final Set<int> trainingWeekdays;
  final int sessionMinutes;
  final String sleep;
  final String stress;
  final PlanScheduleMode scheduleMode;
  final DateTime startDate;
  final String templateName;
  final bool templateExplanationConfirmed;

  PlanDraft copyWith({
    Set<String>? cycles,
    bool? includeRegression,
    int? weeks,
    int? deloadEvery,
    bool clearDeload = false,
    LiftResult? squat,
    LiftResult? bench,
    LiftResult? deadlift,
    String? squatStickingPoint,
    String? benchStickingPoint,
    String? deadliftStickingPoint,
    Map<String, String>? stickingPointDetails,
    List<InjuryInfo>? injuries,
    bool? stoppedTraining,
    String? stopTrainingDuration,
    bool clearStopTrainingDuration = false,
    bool? recentInjury,
    String? recentInjuryTime,
    String? recentInjuryFeeling,
    String? recentInjuryDescription,
    bool clearRecentInjury = false,
    bool? competedRecently,
    int? trainingDaysPerWeek,
    Set<int>? trainingWeekdays,
    int? sessionMinutes,
    String? sleep,
    String? stress,
    PlanScheduleMode? scheduleMode,
    DateTime? startDate,
    String? templateName,
    bool? templateExplanationConfirmed,
  }) {
    return PlanDraft(
      cycles: cycles ?? this.cycles,
      includeRegression: includeRegression ?? this.includeRegression,
      weeks: weeks ?? this.weeks,
      deloadEvery: clearDeload ? null : (deloadEvery ?? this.deloadEvery),
      squat: squat ?? this.squat,
      bench: bench ?? this.bench,
      deadlift: deadlift ?? this.deadlift,
      squatStickingPoint: squatStickingPoint ?? this.squatStickingPoint,
      benchStickingPoint: benchStickingPoint ?? this.benchStickingPoint,
      deadliftStickingPoint:
          deadliftStickingPoint ?? this.deadliftStickingPoint,
      stickingPointDetails: stickingPointDetails ?? this.stickingPointDetails,
      injuries: injuries ?? this.injuries,
      stoppedTraining: stoppedTraining ?? this.stoppedTraining,
      stopTrainingDuration: clearStopTrainingDuration
          ? null
          : (stopTrainingDuration ?? this.stopTrainingDuration),
      recentInjury: recentInjury ?? this.recentInjury,
      recentInjuryTime: clearRecentInjury
          ? null
          : (recentInjuryTime ?? this.recentInjuryTime),
      recentInjuryFeeling: clearRecentInjury
          ? null
          : (recentInjuryFeeling ?? this.recentInjuryFeeling),
      recentInjuryDescription: clearRecentInjury
          ? null
          : (recentInjuryDescription ?? this.recentInjuryDescription),
      competedRecently: competedRecently ?? this.competedRecently,
      trainingDaysPerWeek: trainingDaysPerWeek ?? this.trainingDaysPerWeek,
      trainingWeekdays: trainingWeekdays ?? this.trainingWeekdays,
      sessionMinutes: sessionMinutes ?? this.sessionMinutes,
      sleep: sleep ?? this.sleep,
      stress: stress ?? this.stress,
      scheduleMode: scheduleMode ?? this.scheduleMode,
      startDate: startDate == null ? this.startDate : dateOnly(startDate),
      templateName: templateName ?? this.templateName,
      templateExplanationConfirmed:
          templateExplanationConfirmed ?? this.templateExplanationConfirmed,
    );
  }

  Map<String, dynamic> toJson() => {
    'cycles': cycles.toList(),
    'includeRegression': includeRegression,
    'weeks': weeks,
    'deloadEvery': deloadEvery,
    'squat': squat.toJson(),
    'bench': bench.toJson(),
    'deadlift': deadlift.toJson(),
    'squatStickingPoint': squatStickingPoint,
    'benchStickingPoint': benchStickingPoint,
    'deadliftStickingPoint': deadliftStickingPoint,
    'stickingPointDetails': stickingPointDetails,
    'injuries': injuries.map((item) => item.toJson()).toList(),
    'stoppedTraining': stoppedTraining,
    'stopTrainingDuration': stopTrainingDuration,
    'recentInjury': recentInjury,
    'recentInjuryTime': recentInjuryTime,
    'recentInjuryFeeling': recentInjuryFeeling,
    'recentInjuryDescription': recentInjuryDescription,
    'competedRecently': competedRecently,
    'trainingDaysPerWeek': trainingDaysPerWeek,
    'trainingWeekdays': trainingWeekdays.toList(),
    'sessionMinutes': sessionMinutes,
    'sleep': sleep,
    'stress': stress,
    'scheduleMode': scheduleMode.name,
    'startDate': dateOnly(startDate).toIso8601String(),
    'templateName': templateName,
    'templateExplanationConfirmed': templateExplanationConfirmed,
  };

  factory PlanDraft.fromJson(Map<String, dynamic> json) {
    return PlanDraft(
      cycles: Set<String>.from(json['cycles'] as List),
      includeRegression: json['includeRegression'] as bool,
      weeks: (json['weeks'] as num).toInt(),
      deloadEvery: (json['deloadEvery'] as num?)?.toInt(),
      squat: LiftResult.fromJson(json['squat'] as Map<String, dynamic>),
      bench: LiftResult.fromJson(json['bench'] as Map<String, dynamic>),
      deadlift: LiftResult.fromJson(json['deadlift'] as Map<String, dynamic>),
      squatStickingPoint: json['squatStickingPoint'] as String,
      benchStickingPoint: json['benchStickingPoint'] as String,
      deadliftStickingPoint: json['deadliftStickingPoint'] as String,
      stickingPointDetails: Map<String, String>.from(
        json['stickingPointDetails'] as Map? ?? const {},
      ),
      injuries: (json['injuries'] as List? ?? const [])
          .map((item) => InjuryInfo.fromJson(item as Map<String, dynamic>))
          .toList(),
      stoppedTraining: json['stoppedTraining'] as bool,
      stopTrainingDuration: json['stopTrainingDuration'] as String?,
      recentInjury: json['recentInjury'] as bool,
      recentInjuryTime: json['recentInjuryTime'] as String?,
      recentInjuryFeeling: json['recentInjuryFeeling'] as String?,
      recentInjuryDescription: json['recentInjuryDescription'] as String?,
      competedRecently: json['competedRecently'] as bool,
      trainingDaysPerWeek: (json['trainingDaysPerWeek'] as num).toInt(),
      trainingWeekdays: Set<int>.from(json['trainingWeekdays'] as List),
      sessionMinutes: (json['sessionMinutes'] as num).toInt(),
      sleep: json['sleep'] as String,
      stress: json['stress'] as String,
      scheduleMode: PlanScheduleMode.values.byName(
        json['scheduleMode'] as String,
      ),
      startDate: DateTime.parse(json['startDate'] as String),
      templateName: json['templateName'] as String,
      templateExplanationConfirmed:
          json['templateExplanationConfirmed'] as bool,
    );
  }
}

class ScheduledTrainingDay {
  const ScheduledTrainingDay({
    required this.week,
    required this.date,
    required this.isDeload,
  });

  final int week;
  final DateTime date;
  final bool isDeload;
}

class PlanScheduleGenerator {
  const PlanScheduleGenerator();

  List<ScheduledTrainingDay> generate({
    required DateTime startDate,
    required PlanScheduleMode mode,
    required int weeks,
    required int trainingDaysPerWeek,
    required Set<int> weekdays,
    int? deloadEvery,
    bool enforcePlanRange = true,
  }) {
    if (weeks < 1) {
      throw ArgumentError.value(weeks, 'weeks', '必须至少为1周');
    }
    if (enforcePlanRange && (weeks < 4 || weeks > 12)) {
      throw ArgumentError.value(weeks, 'weeks', '必须为4到12周');
    }
    if (trainingDaysPerWeek < 1 || trainingDaysPerWeek > 7) {
      throw ArgumentError.value(
        trainingDaysPerWeek,
        'trainingDaysPerWeek',
        '必须为1到7天',
      );
    }
    if (mode == PlanScheduleMode.weekdays &&
        weekdays.length != trainingDaysPerWeek) {
      throw ArgumentError('训练天数与选择的星期数量不一致');
    }
    if (weekdays.any((day) => day < 1 || day > 7)) {
      throw ArgumentError('星期必须在1到7之间');
    }
    if (deloadEvery != null && ![2, 3, 4].contains(deloadEvery)) {
      throw ArgumentError.value(deloadEvery, 'deloadEvery');
    }

    final start = dateOnly(startDate);
    final sessions = <ScheduledTrainingDay>[];
    final sessionCount = weeks * trainingDaysPerWeek;
    for (var index = 0; index < sessionCount; index++) {
      final week = index ~/ trainingDaysPerWeek + 1;
      final weekStart = start.add(Duration(days: (week - 1) * 7));
      final dates = <DateTime>[];
      if (mode == PlanScheduleMode.weekdays) {
        final offsets =
            weekdays
                .map((weekday) => (weekday - start.weekday + 7) % 7)
                .toList()
              ..sort();
        for (final offset in offsets) {
          dates.add(weekStart.add(Duration(days: offset)));
        }
      } else {
        for (final offset in _intervalOffsets(trainingDaysPerWeek)) {
          dates.add(weekStart.add(Duration(days: offset)));
        }
      }
      final date = dates[index % trainingDaysPerWeek];
      sessions.add(
        ScheduledTrainingDay(
          week: week,
          date: date,
          isDeload: deloadEvery != null && week % deloadEvery == 0,
        ),
      );
    }
    return sessions;
  }

  List<int> _intervalOffsets(int days) {
    if (days == 1) return const [0];
    if (days == 2) return const [0, 3];
    if (days == 3) return const [0, 2, 4];
    if (days == 4) return const [0, 2, 4, 6];
    if (days == 5) return const [0, 1, 2, 4, 5];
    if (days == 6) return const [0, 1, 2, 3, 4, 6];
    return const [0, 1, 2, 3, 4, 5, 6];
  }
}

DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);
