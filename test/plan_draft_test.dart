import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';

void main() {
  test('plan draft serializes all schedule modes and details', () {
    final draft = PlanDraft(
      cycles: {'储备期', 'Peaking'},
      includeRegression: true,
      weeks: 12,
      deloadEvery: null,
      injuries: const [InjuryInfo(area: '膝盖', description: '深蹲底部轻微不适')],
      trainingDaysPerWeek: 4,
      trainingWeekdays: {1, 2, 4, 6},
      scheduleMode: PlanScheduleMode.interval,
      startDate: DateTime(2026, 12, 1),
      templateName: '老牛计划',
      templateExplanationConfirmed: true,
    );

    final restored = PlanDraft.fromJson(draft.toJson());

    expect(restored.cycles, {'储备期', 'Peaking'});
    expect(restored.includeRegression, isTrue);
    expect(restored.weeks, 12);
    expect(restored.deloadEvery, isNull);
    expect(restored.injuries.single.description, '深蹲底部轻微不适');
    expect(restored.scheduleMode, PlanScheduleMode.interval);
    expect(restored.startDate, DateTime(2026, 12, 1));
    expect(restored.templateName, '老牛计划');
  });
}
