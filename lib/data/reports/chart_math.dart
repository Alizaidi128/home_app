import 'dart:math' as math;

/// A rounded top for an axis and the steps up to it: 0..top in [steps] equal
/// parts, each a "nice" number (1, 2, 2.5, 5 times a power of ten).
({double top, double step}) niceAxis(double maxValue, {int steps = 4}) {
  if (maxValue <= 0) return (top: 1, step: 1 / steps);
  final raw = maxValue / steps;
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final n = raw / mag;
  final nice = n <= 1 ? 1 : (n <= 2 ? 2 : (n <= 2.5 ? 2.5 : (n <= 5 ? 5 : 10)));
  final step = nice * mag;
  return (top: step * ((maxValue / step).ceil().clamp(1, 1000000)), step: step);
}

/// Short axis text for money: 800, 12k, 1.5L (lakh), 2.4Cr (crore), using the
/// South Asian units this app's amounts are grouped in.
String compactMoney(double v) {
  final a = v.abs();
  String t(double x) =>
      x == x.roundToDouble() ? x.toInt().toString() : x.toStringAsFixed(1);
  final s = a >= 10000000
      ? '${t(a / 10000000)}Cr'
      : a >= 100000
      ? '${t(a / 100000)}L'
      : a >= 1000
      ? '${t(a / 1000)}k'
      : t(a);
  return v < 0 ? '-$s' : s;
}
