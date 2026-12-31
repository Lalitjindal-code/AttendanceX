/// Formats an attendance percentage without rounding up to a goal that
/// has not actually been met (74.96% against a 75% goal must not display
/// as "75.0%" while the status still says below target).
String formatPercentForGoal(
  double value,
  double goal, {
  int fractionDigits = 1,
}) {
  var shown = value;
  if (value < goal) {
    final factor = fractionDigits == 0 ? 1.0 : 10.0;
    final rounded = double.parse(value.toStringAsFixed(fractionDigits));
    if (rounded >= goal) {
      shown = (value * factor).floor() / factor;
    }
  }
  return shown.toStringAsFixed(fractionDigits);
}
