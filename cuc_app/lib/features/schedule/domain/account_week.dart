import 'package:cuc_page/core/time/calendar.dart';

/// One already resolved week returned by readAcademic({part:'timetable',week}).
final class AccountLesson {
  const AccountLesson({
    required this.day,
    required this.firstPeriod,
    required this.lastPeriod,
    required this.name,
    required this.room,
    required this.teacher,
    required this.start,
    required this.end,
    this.code = '',
    this.section = '',
    this.classId = '',
    this.change = '',
  });

  final int day, firstPeriod, lastPeriod, start, end;
  final String name, room, teacher;
  final String code, section, classId, change;
  int get slot => (firstPeriod - 1) ~/ 2;
}

final class AccountWeek {
  const AccountWeek._(this.week, this.first, this.items);
  final int week, first;
  final List<AccountLesson> items;

  /// ZZC sizes the calendar, not each row's SKZC. The school can end a
  /// mask at its last meeting, e.g. 01010101 means weeks 2/4/6/8 even
  /// with 17 teaching weeks. Missing trailing bits never imply a class.
  static Map<int, AccountWeek> semester(
    Map<String, dynamic> raw,
    AccountWeek current,
  ) {
    final rows = raw['termClasses'];
    if (rows is! List) return {current.first: current};
    final count = int.tryParse('${raw['calendar']['ZZC']}') ?? 0;
    if (count < 1 || count > 60) throw const FormatException('教学周数无效');
    final classes = List.generate(count, (_) => <Map>[]);
    for (final row in rows) {
      if (row is! Map) throw const FormatException('排课记录无效');
      final mask = row['SKZC'];
      if (mask is! String || !RegExp(r'^[01]+$').hasMatch(mask)) {
        throw const FormatException('排课周次无效');
      }
      for (int i = 0; i < count && i < mask.length; i++) {
        if (mask[i] == '1') classes[i].add(row);
      }
    }
    final result = <int, AccountWeek>{};
    for (int i = 0; i < count; i++) {
      final resolved = i + 1 == current.week
          ? current
          : AccountWeek.parse({
              ...raw,
              'week': i + 1,
              'classes': classes[i],
              'changes': raw['termChanges'],
            });
      result[resolved.first] = resolved;
    }
    return result;
  }

  // The timetable uses one display axis. Do not silently render a different
  // semester's clock against it, or expand the raw term list into one week.
  factory AccountWeek.parse(Map<String, dynamic> input) {
    const invalid = FormatException('Invalid week or time axis');
    int number(Object? v) => int.tryParse('$v') ?? (throw invalid);
    String field(Object? v) => v is String ? v.trim() : '';
    int minute(Object? v) {
      final hit = RegExp(r'^(\d{1,2}):([0-5]\d)(?::00)?$').firstMatch(field(v));
      if (hit == null || number(hit[1]) > 23) throw invalid;
      return number(hit[1]) * 60 + number(hit[2]);
    }

    final week = number(input['week']);
    final cal = input['calendar'];
    final axis = input['periods'];
    final rows = input['classes'];
    if (cal is! Map ||
        axis is! List ||
        rows is! List ||
        week < 1 ||
        week > number(cal['ZZC'])) {
      throw invalid;
    }
    final startDate = field(cal['XQKSRQ']).split(RegExp('[ T]')).first;
    final termStart = DateTime.tryParse('${startDate}T00:00:00Z');
    if (termStart == null ||
        termStart.weekday != DateTime.monday ||
        termStart.toIso8601String().split('T').first != startDate) {
      throw invalid;
    }
    final first = dayIndex(termStart) + (week - 1) * 7;
    final seen = <int>{};
    for (final p in axis) {
      if (p is! Map) throw invalid;
      final n = number(p['DM']);
      if (n < 1 || n > cucPeriods.length || !seen.add(n)) throw invalid;
      final actual = cucPeriods[n - 1];
      if (minute(p['KSSJ']) != actual.start ||
          minute(p['JSSJ']) != actual.end) {
        throw invalid;
      }
    }
    if (seen.length != cucPeriods.length) throw invalid;
    final result = <AccountLesson>[];
    for (final r in rows) {
      if (r is! Map) throw invalid;
      final weekday = number(r['SKXQ']);
      final a = number(r['KSJC']), b = number(r['JSJC']);
      if (weekday < 1 || weekday > 7 || a < 1 || b < a || b > axis.length) {
        throw invalid;
      }
      final interval = lessonTime(a, b);
      final title = field(r['KCM']);
      if (title.isEmpty) throw invalid;
      String value(String key) => r[key]?.toString().trim() ?? '';
      // The class list already reflects adjustments. Annotate only exact
      // matches, never move a class twice.
      var change = '';
      if (input['changes'] case final List adjustments) {
        for (final c in adjustments.whereType<Map>()) {
          final mask = field(c['XSKZC']);
          if (mask.length < week ||
              mask[week - 1] != '1' ||
              value('JXBID').isEmpty ||
              value('JXBID') != c['JXBID'].toString() ||
              '${c['XSKXQ']}' != '$weekday' ||
              '${c['XKSJC']}' != '$a' ||
              '${c['XJSJC']}' != '$b') {
            continue;
          }
          final previous = field(c['JASMC']);
          change = previous.isNotEmpty && previous != field(c['XJASMC'])
              ? '原教室 $previous'
              : '教务调课';
        }
      }
      final room = [
        field(r['JXLDM_DISPLAY']),
        field(r['JASMC']),
      ].where((s) => s.isNotEmpty).join(' ');
      result.add(
        AccountLesson(
          day: first + weekday - 1,
          firstPeriod: a,
          lastPeriod: b,
          name: title,
          code: value('KCH'),
          section: value('KXH'),
          classId: value('JXBID'),
          change: change,
          teacher: field(r['SKJS']),
          room: room.isEmpty ? '地点待定' : room,
          start: interval.start,
          end: interval.end,
        ),
      );
    }
    result.sort(
      (a, b) =>
          a.day == b.day ? a.start.compareTo(b.start) : a.day.compareTo(b.day),
    );
    return AccountWeek._(week, first, List.unmodifiable(result));
  }
}
