import 'package:intl/intl.dart';

import 'data/models.dart';

/// "฿48,250.00". BizCore's amounts always show two decimals.
String money(num amount, String currency) => NumberFormat.currency(
  symbol: NumberFormat.simpleCurrency(name: currency).currencySymbol,
  decimalDigits: 2,
).format(amount);

/// "7.5 days", "1 day".
String dayCount(double n) => '${number(n)} ${n == 1 ? 'day' : 'days'}';

/// "7.5" or "7".
String number(double n) => NumberFormat('#,##0.##').format(n);

/// "8 h 05 min", "45 min".
String duration(int minutes) {
  final (h, m) = (minutes ~/ 60, minutes % 60);
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h ${'$m'.padLeft(2, '0')} min';
}

String monthName(DateTime d) => DateFormat('MMMM y').format(d);

/// "Mon, 12 Jan".
String weekday(DateTime d) => DateFormat('EEE, d MMM').format(d);

String day(DateTime d) => DateFormat('d MMM y').format(d);

/// "12 Jan 2027", "12–14 Jan 2027" or "30 Jan – 2 Feb 2027".
String days(DateTime from, DateTime? to) {
  if (to == null || (from.year, from.month, from.day) == (to.year, to.month, to.day)) return day(from);
  if (from.year != to.year) return '${day(from)} – ${day(to)}';
  if (from.month != to.month) return '${DateFormat('d MMM').format(from)} – ${day(to)}';
  return '${from.day}–${day(to)}';
}

int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// "Just now", "3 hours ago", "Yesterday", "4 days ago", then the date.
String ago(DateTime at, DateTime now) {
  final local = at.toLocal();
  final past = now.difference(local);
  if (past.inMinutes < 1) return 'Just now';
  if (past.inMinutes < 60) return '${past.inMinutes} min ago';
  final n = daysBetween(local, now);
  if (n == 0) return past.inHours == 1 ? '1 hour ago' : '${past.inHours} hours ago';
  if (n == 1) return 'Yesterday';
  return n < 7 ? '$n days ago' : day(local);
}

String fileSize(int bytes) =>
    bytes < 1024 * 1024 ? '${(bytes / 1024).ceil()} KB' : '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';

String fact(Fact f, String currency) => switch ((f.type, f.value)) {
  (FactType.money, final num n) => money(n, currency),
  (FactType.date, final String s) => switch (DateTime.tryParse(s)) {
    final d? => day(d),
    null => s,
  },
  (_, final v) => '$v',
};

extension NullIfEmpty on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
