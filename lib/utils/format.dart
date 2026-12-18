// Small text formatting helpers shared by the Marks and Grades screens.

/// Shows a number without a needless ".0": 8.0 → "8", 26.5 → "26.5".
String formatNumber(double value) {
  if (value == value.roundToDouble()) {
    return value.toInt().toString();
  }
  return value.toString();
}

/// Shows a percentage with one decimal place: 65.5 → "65.5%".
String formatPercent(double value) {
  return '${value.toStringAsFixed(1)}%';
}
