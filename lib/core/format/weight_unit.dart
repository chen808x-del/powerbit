/// Display unit for weights.
///
/// Everything is stored in kilograms; this enum only affects how weights are
/// shown and how typed numbers are interpreted.
enum WeightUnit { kg, lb }

const double poundsPerKilogram = 2.2046226218;

WeightUnit weightUnitFromName(String? name) {
  return name == WeightUnit.lb.name ? WeightUnit.lb : WeightUnit.kg;
}

extension WeightUnitLabel on WeightUnit {
  String get label => this == WeightUnit.lb ? 'lb' : 'kg';

  String get shortLabel => label;
}

/// Converts a stored kilogram value into the display unit.
double weightInUnit(double kilograms, WeightUnit unit) {
  return unit == WeightUnit.lb ? kilograms * poundsPerKilogram : kilograms;
}

/// Converts a number typed in [unit] into kilograms.
double weightToKilograms(double value, WeightUnit unit) {
  return unit == WeightUnit.lb ? value / poundsPerKilogram : value;
}

/// Rounds typed input to the step a gym actually uses (0.5 in either unit) and
/// returns the kilogram value rounded to two decimals.
double typedWeightToKilograms(double typed, WeightUnit unit) {
  final rounded = (typed * 2).round() / 2;
  final kilograms = weightToKilograms(rounded, unit);
  return (kilograms * 100).round() / 100;
}

/// Formats a stored kilogram value for display, trimming trailing zeros.
String formatWeightValue(double kilograms, WeightUnit unit) {
  final value = weightInUnit(kilograms, unit);
  final rounded = (value * 10).round() / 10;
  if ((rounded - rounded.roundToDouble()).abs() < 0.001) {
    return rounded.toStringAsFixed(0);
  }
  return rounded.toStringAsFixed(1);
}
