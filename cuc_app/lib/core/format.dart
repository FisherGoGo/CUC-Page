import 'package:cuc_page/core/time/calendar.dart';

String joined(Iterable<String> parts) =>
    parts.where((p) => p.isNotEmpty).join('  ·  ');
String compactDay(int day) {
  final at = date(day);
  return '${at.month}/${at.day}';
}

String fullDay(int day) => '${dayName(day)}  周${weekName(day)}';
String clock(DateTime d) => time(d.hour * 60 + d.minute);
String dayLabel(int day, int today) => switch (day - today) {
  0 => '今天',
  1 => '明天',
  -1 => '昨天',
  _ => dayName(day),
};
String semesterName(String raw) {
  final m = RegExp(r'^(\d{4})-?(\d{4})-?([12])$').firstMatch(raw);
  if (m == null) return raw;
  return m[3] == '1' ? '${m[1]} 秋季学期' : '${m[2]} 春季学期';
}

String credits(num? value) => value == null
    ? '—'
    : value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

String syncStamp(DateTime utc) {
  final t = utc.toLocal();
  String pad(int v) => v.toString().padLeft(2, '0');
  return '${t.month}/${t.day} ${pad(t.hour)}:${pad(t.minute)}';
}
