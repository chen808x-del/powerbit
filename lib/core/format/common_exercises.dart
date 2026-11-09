import '../../features/plan/training_plan.dart';

/// A fixed picklist used whenever the user adds an exercise during correction.
const List<String> commonExercises = [
  '深蹲',
  '卧推',
  '硬拉',
  '肩推',
  '划船',
  '引体向上',
  '二头弯举',
  '三头下压',
  '罗马尼亚硬拉',
  '相扑硬拉',
  '借力推',
];

/// Label of the list entry that lets the user type their own exercise name.
const String customExerciseLabel = '自定义…';

/// Maps an exercise name to the lift category used by statistics and history.
LiftType liftTypeForName(String name) {
  if (name.contains('深蹲')) return LiftType.squat;
  if (name.contains('卧推') || name.contains('借力推')) return LiftType.bench;
  if (name.contains('硬拉')) return LiftType.deadlift;
  return LiftType.accessory;
}
