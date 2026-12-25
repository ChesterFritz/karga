const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String liters(double v) => '${tenths(v)} L';

/// 42.0 reads "42", 5.5 reads "5.5".
String tenths(double v) {
  final s = v.toStringAsFixed(1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

/// Whole pesos with a thousands comma, no peso sign.
String pesos(double v) => v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

String drivers(int n) => n == 1 ? '1 driver' : '$n drivers';

String distance(double m) => m < 950 ? '${(m / 10).round() * 10} m' : '${(m / 1000).toStringAsFixed(m < 9500 ? 1 : 0)} km';

String clock(DateTime t) => '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';

String date(DateTime t) => '${_months[t.month - 1]} ${t.day}';

/// "today", "yesterday" or "Dec 23".
String day(DateTime t, DateTime now) {
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(t.year, t.month, t.day)).inHours / 24;
  if (days < .5) return 'today';
  return days < 1.5 ? 'yesterday' : date(t);
}

/// The same with the time while it is still useful.
String moment(DateTime t, DateTime now) {
  if (now.difference(t).inMinutes < 1) return 'just now';
  final d = day(t, now);
  return d == 'today' || d == 'yesterday' ? '$d ${clock(t)}' : d;
}

String span(DateTime from, DateTime to) => date(from) == date(to) ? date(from) : from.month == to.month ? '${date(from)} to ${to.day}' : '${date(from)} to ${date(to)}';
