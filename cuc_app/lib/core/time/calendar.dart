/// Civil day numbers are persisted in alert keys. Keep the epoch stable.
/// UTC components here encode Beijing wall-clock values, independent of DST.
final origin = DateTime.utc(2026, 11, 18);
DateTime date(int d) => origin.add(Duration(days: d));
int dayIndex(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).difference(origin).inDays;
int monday(int d) => d - (d + origin.weekday - DateTime.monday) % 7;
String weekName(int d) => '一二三四五六日'[(d + origin.weekday - DateTime.monday) % 7];
String dayName(int d) => '${date(d).month}月${date(d).day}日';
String time(int n) =>
    '${(n ~/ 60).toString().padLeft(2, "0")}:${(n % 60).toString().padLeft(2, "0")}';
String duration(int n) =>
    [if (n >= 60) '${n ~/ 60} 小时', if (n % 60 > 0) '${n % 60} 分钟'].join(' ');

/// Minutes after midnight in Beijing. Source: bkjw wdkb/cxjcdysj,
/// 2026-12-26. These boundaries differ from the portal at periods 6–8.
class BellTime {
  const BellTime(int sh, int sm, int eh, int em)
    : start = sh * 60 + sm,
      end = eh * 60 + em;
  const BellTime.span(this.start, this.end);
  final int start, end;
  String get label => '${time(start)} – ${time(end)}';
}

const cucPeriods = [
  BellTime(8, 0, 8, 50),
  BellTime(9, 0, 9, 50),
  BellTime(10, 10, 11, 0),
  BellTime(11, 10, 12, 0),
  BellTime(13, 30, 14, 20),
  BellTime(14, 20, 15, 10),
  BellTime(15, 30, 16, 20),
  BellTime(16, 20, 17, 0),
  BellTime(18, 0, 18, 50),
  BellTime(19, 0, 19, 50),
  BellTime(20, 0, 20, 50),
  BellTime(21, 0, 21, 50),
];

/// KSJC and JSJC are one-based and inclusive. A class can span breaks.
BellTime lessonTime(int first, int last) {
  RangeError.checkValueInInterval(first, 1, cucPeriods.length, 'KSJC');
  RangeError.checkValueInInterval(last, first, cucPeriods.length, 'JSJC');
  return BellTime.span(cucPeriods[first - 1].start, cucPeriods[last - 1].end);
}

// The compact grid groups two periods per row. All 12 individual
// periods are available from the time axis, including unused evening slots.
final periods = List<BellTime>.unmodifiable([
  for (int n = 1; n <= cucPeriods.length; n += 2) lessonTime(n, n + 1),
]);
