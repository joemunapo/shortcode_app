/// Zimbabwe is UTC+2 all year, so reports do not depend on the phone's zone.
const _offset = Duration(hours: 2);

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

DateTime _local(DateTime time) => time.toUtc().add(_offset);

String _two(int value) => value.toString().padLeft(2, '0');

/// `13:37`
String formatClock(DateTime time) {
  final t = _local(time);
  return '${_two(t.hour)}:${_two(t.minute)}';
}

/// `Sat 26 Dec`
String formatDay(DateTime time) {
  final t = _local(time);
  return '${_days[t.weekday - 1]} ${t.day} ${_months[t.month - 1]}';
}

/// `26 Dec 2026`
String formatDate(DateTime time) {
  final t = _local(time);
  return '${t.day} ${_months[t.month - 1]} ${t.year}';
}

bool isSameHarareDay(DateTime a, DateTime b) {
  final x = _local(a), y = _local(b);
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

/// The UTC instant at which the Harare day containing [time] began.
DateTime startOfHarareDay(DateTime time) {
  final t = _local(time);
  return DateTime.utc(t.year, t.month, t.day).subtract(_offset);
}

/// The UTC instant for a Harare wall-clock date and time.
DateTime fromHarare(int year, int month, int day, int hour, int minute) =>
    DateTime.utc(year, month, day, hour, minute).subtract(_offset);

/// Harare wall-clock fields for [time], for date and time pickers.
DateTime toHarareWallClock(DateTime time) {
  final t = _local(time);
  return DateTime(t.year, t.month, t.day, t.hour, t.minute);
}

/// `13:37` today, otherwise `24 Dec 2026, 16:20`.
String formatWhen(DateTime time, DateTime now) => isSameHarareDay(time, now)
    ? formatClock(time)
    : '${formatDate(time)}, ${formatClock(time)}';
