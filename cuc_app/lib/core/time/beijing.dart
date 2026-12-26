typedef BeijingTime = ({
  int year,
  int month,
  int day,
  int hour,
  int minute,
  int second,
  int microsecond,
});

final _iso = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,9}))?)?'
  r'([zZ]|[+-]\d{2}:?\d{2})?$',
);

/// Return Beijing civil time, never the device-local calendar. A timestamp with
/// no offset is treated as an already-local school time. Reject normalized dates.
BeijingTime? beijingDeadline(Object? value) {
  if (value is! String) return null;
  final m = _iso.firstMatch(value.trim());
  if (m == null) return null;
  final year = int.parse(m[1]!),
      month = int.parse(m[2]!),
      day = int.parse(m[3]!);
  final hour = int.parse(m[4]!),
      minute = int.parse(m[5]!),
      second = int.parse(m[6] ?? '0');
  final fraction = int.parse((m[7] ?? '').padRight(6, '0').substring(0, 6));
  final date = DateTime.utc(year, month, day, hour, minute, second);
  if (date.year != year ||
      date.month != month ||
      date.day != day ||
      hour > 23 ||
      minute > 59 ||
      second > 59) {
    return null;
  }
  final zone = (m[8] ?? '+0800').replaceAll(':', '');
  var offset = 0;
  if (zone.length > 1) {
    final h = int.parse(zone.substring(1, 3)),
        mins = int.parse(zone.substring(3));
    if (h > 14 || mins > 59 || h == 14 && mins != 0) return null;
    offset = (zone.startsWith('-') ? -1 : 1) * (h * 60 + mins);
  }
  final local = date.add(Duration(minutes: 8 * 60 - offset));
  return (
    year: local.year,
    month: local.month,
    day: local.day,
    hour: local.hour,
    minute: local.minute,
    second: local.second,
    microsecond: fraction,
  );
}

/// Convert ISO or school-local time to the same representation as dayIndex.
DateTime? schoolTimestamp(Object? value) {
  final d = beijingDeadline(value);
  return d == null
      ? null
      : DateTime.utc(
          d.year,
          d.month,
          d.day,
          d.hour,
          d.minute,
          d.second,
          d.microsecond ~/ 1000,
          d.microsecond % 1000,
        );
}
