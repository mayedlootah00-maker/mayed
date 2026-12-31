/// Dollar text for the dashboard, charts, and holdings.
/// Values at or above $1 keep 2 decimals. Smaller prices use more decimals so
/// coins such as SHIB do not show as $0.00.
String formatUsd(double value) {
  if (value == 0) return '\$0.00';
  final abs = value.abs();
  final digits = abs >= 1
      ? 2
      : abs >= 0.01
          ? 4
          : 8;
  return '\$${value.toStringAsFixed(digits)}';
}
