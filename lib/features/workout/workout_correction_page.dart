import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/load_system.dart';
import 'workout_log.dart';
import 'workout_repository.dart';

class WorkoutCorrectionPage extends ConsumerStatefulWidget {
  const WorkoutCorrectionPage({super.key, required this.workout});

  final WorkoutLog workout;

  @override
  ConsumerState<WorkoutCorrectionPage> createState() =>
      _WorkoutCorrectionPageState();
}

class _WorkoutCorrectionPageState extends ConsumerState<WorkoutCorrectionPage> {
  late WorkoutLog _workout = widget.workout;
  late final TextEditingController _comment = TextEditingController(
    text: widget.workout.comment ?? '',
  );
  bool _saving = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('纠正训练记录')),
      body: ListView(
        padding: appPagePadding(context),
        children: [
          for (
            var exerciseIndex = 0;
            exerciseIndex < _workout.exercises.length;
            exerciseIndex++
          )
            _CorrectExercise(
              exercise: _workout.exercises[exerciseIndex],
              onChanged: (exercise) {
                final exercises = [..._workout.exercises];
                exercises[exerciseIndex] = exercise;
                setState(
                  () => _workout = _workout.copyWith(exercises: exercises),
                );
              },
            ),
          const SizedBox(height: 12),
          DropdownButtonFormField<WorkoutFeeling>(
            initialValue: _workout.feeling,
            decoration: const InputDecoration(labelText: '训练感受'),
            items: WorkoutFeeling.values
                .map(
                  (item) =>
                      DropdownMenuItem(value: item, child: Text(item.label)),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() => _workout = _workout.copyWith(feeling: value));
              }
            },
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _comment,
            maxLines: 4,
            decoration: const InputDecoration(labelText: '补充感受'),
            onChanged: (value) {
              _workout = _workout.copyWith(comment: value);
            },
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '保存中…' : '保存纠正'),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      ref.read(workoutRepositoryProvider).save(_workout);
      ref.invalidate(workoutByIdProvider(_workout.id));
      ref.invalidate(workoutLogsProvider);
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _CorrectExercise extends StatelessWidget {
  const _CorrectExercise({required this.exercise, required this.onChanged});

  final PerformedExercise exercise;
  final ValueChanged<PerformedExercise> onChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              exercise.name,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            for (var index = 0; index < exercise.sets.length; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(width: 46, child: Text('第${index + 1}组')),
                    Expanded(
                      child: _CorrectionField(
                        value:
                            exercise.sets[index].actualWeightKg ??
                            exercise.sets[index].planned.weightKg,
                        label: 'kg',
                        onChanged: (value) {
                          final sets = [...exercise.sets];
                          sets[index] = sets[index].copyWith(
                            actualWeightKg: value,
                          );
                          onChanged(exercise.copyWith(sets: sets));
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _CorrectionField(
                        value:
                            (exercise.sets[index].actualReps ??
                                    exercise.sets[index].planned.reps)
                                .toDouble(),
                        label: '次数',
                        onChanged: (value) {
                          final sets = [...exercise.sets];
                          sets[index] = sets[index].copyWith(
                            actualReps: value.round(),
                          );
                          onChanged(exercise.copyWith(sets: sets));
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _CorrectionField(
                        value:
                            exercise.sets[index].actualRpe ??
                            exercise.sets[index].planned.rpe,
                        label: 'RPE',
                        onChanged: (value) {
                          final sets = [...exercise.sets];
                          sets[index] = sets[index].copyWith(actualRpe: value);
                          onChanged(exercise.copyWith(sets: sets));
                        },
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CorrectionField extends StatelessWidget {
  const _CorrectionField({
    required this.value,
    required this.label,
    required this.onChanged,
  });

  final double value;
  final String label;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: value == value.roundToDouble()
          ? value.toInt().toString()
          : value.toString(),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: (text) {
        final parsed = double.tryParse(text);
        if (parsed != null) onChanged(parsed);
      },
    );
  }
}
