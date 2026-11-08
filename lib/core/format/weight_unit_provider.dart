import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/local_database.dart';
import 'weight_unit.dart';

/// Global display unit preference, remembered between launches.
///
/// The choice only changes display and typed input; stored weights stay in
/// kilograms.
final weightUnitProvider = NotifierProvider<WeightUnitController, WeightUnit>(
  WeightUnitController.new,
);

class WeightUnitController extends Notifier<WeightUnit> {
  static const storageKey = 'weight_unit';

  @override
  WeightUnit build() {
    final stored = ref.watch(databaseProvider).getSetting(storageKey);
    return weightUnitFromName(stored);
  }

  void setUnit(WeightUnit unit) {
    if (state == unit) return;
    ref.read(databaseProvider).setSetting(storageKey, unit.name);
    state = unit;
  }

  void toggle() {
    setUnit(state == WeightUnit.kg ? WeightUnit.lb : WeightUnit.kg);
  }
}
