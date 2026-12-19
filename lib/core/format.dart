/// Formats a PKR amount with South Asian digit grouping: Rs 1,24,500.
String pkr(num value, {bool symbol = true}) {
  final n = value.round().abs();
  final s = n.toString();
  String out;
  if (s.length <= 3) {
    out = s;
  } else {
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    out = '${parts.join(',')},$last3';
  }
  return '${value < 0 ? '-' : ''}${symbol ? 'Rs ' : ''}$out';
}

String dueLabel(int days) {
  if (days < 0) return 'Overdue';
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  return 'In $days days';
}
