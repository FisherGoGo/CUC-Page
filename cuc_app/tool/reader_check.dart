import 'dart:convert';
import 'dart:math' as math;

import 'package:cuc_page/core/time/beijing.dart';

export 'package:cuc_page/core/time/beijing.dart';

typedef _Row = Map<String, dynamic>;
typedef _Stats = Map<String, Object>;

/// Never attach input, a decoder exception or a stack trace to a public error.
final class ReaderInputException implements Exception {
  const ReaderInputException();

  @override
  String toString() => 'ReaderInputException';
}

/// Ignore browser banners, including JSON-looking lines. Do not mix snapshots.
Future<Map<String, Object>> checkReaderStream(Stream<List<int>> input) async {
  const prefix = 'CUC_INPUT=';
  try {
    _Stats? result;
    await for (final line
        in input.transform(utf8.decoder).transform(const LineSplitter())) {
      if (!line.startsWith(prefix)) continue;
      if (result != null) throw const ReaderInputException();
      final data = jsonDecode(line.substring(prefix.length));
      if (data is! _Row) throw const ReaderInputException();
      result = _check(data);
    }
    return result ?? (throw const ReaderInputException());
  } catch (_) {
    throw const ReaderInputException();
  }
}

_Row? _row(Object? value) => value is _Row ? value : null;
List<_Row>? _rows(Object? value) =>
    value is List && value.every((item) => item is _Row)
    ? value.cast<_Row>()
    : null;
bool _text(Object? value) => value is String && value.trim().isNotEmpty;
int? _integer(Object? value) {
  if (value is int && value >= 0) return value;
  if (value is String && RegExp(r'^\d+$').hasMatch(value)) {
    return int.tryParse(value);
  }
  return null;
}

num? _number(Object? value) {
  final n = value is num
      ? value
      : value is String
      ? num.tryParse(value)
      : null;
  return n != null && n.isFinite && n >= 0 ? n : null;
}

// Only hard-coded field names, booleans and computed cardinalities may leave here.
_Stats _check(_Row input) {
  final result = <String, Object>{'input': true};
  var present = 0, ok = true, complete = true;
  void section(String key, _Stats Function(_Row data) parse) {
    final data = _row(input[key]);
    if (data == null) {
      complete = false;
      ok = ok && input[key] == null;
      result[key] = {'available': false};
      return;
    }
    present++;
    final stats = parse(data);
    ok = ok && stats['ok'] == true;
    complete = complete && stats['complete'] != false;
    result[key] = {'available': true, ...stats};
  }

  final portal = _TaskList(_row(input['portal'])?['courseTasks']);
  final lms = _TaskList(_row(input['lms'])?['courseTasks']);
  section('portal', (data) {
    final lessons = _rows(data['lessonEvents']);
    final calendar = _rows(data['calendarEvents']);
    return {
      ...portal.stats,
      'signedIn': data['signedIn'] == true,
      if (lessons != null) 'lessonEvents': lessons.length,
      if (calendar != null) 'calendarEvents': calendar.length,
      'complete':
          portal.rows != null &&
          lessons != null &&
          calendar != null &&
          data['signedIn'] != null,
      'ok':
          portal.valid &&
          data['signedIn'] == true &&
          (data['lessonEvents'] == null || lessons != null) &&
          (data['calendarEvents'] == null || calendar != null),
    };
  });
  section('timetable', _timetable);
  section('exams', _exams);
  section('progress', _progress);
  section(
    'lms',
    (_) => {...lms.stats, 'complete': lms.rows != null, 'ok': lms.valid},
  );
  section('detail', (data) => _detail(data, lms.rows != null ? lms : portal));
  if (portal.rows != null && lms.rows != null) {
    final matches = portal.tasks.entries
        .where((e) => lms.tasks[e.key] == e.value)
        .length;
    final agree =
        portal.valid &&
        lms.valid &&
        matches == portal.rows!.length &&
        matches == lms.rows!.length;
    result['taskMatch'] = {'matched': matches, 'ok': agree};
    ok = ok && agree;
  }
  result['complete'] = complete;
  result['ok'] = present > 0 && ok;
  return result;
}

// Accept 8:00, 08:00:00 and compact school period codes such as 0800.
final _clock = RegExp(r'^(\d{1,2}):?(\d{2})(?::?(\d{2}))?$');

int? _seconds(Object? value) {
  if (value is! String && value is! int) return null;
  final match = _clock.firstMatch(value.toString().trim());
  if (match == null) return null;
  final h = int.parse(match[1]!),
      m = int.parse(match[2]!),
      s = int.parse(match[3] ?? '0');
  if (h > 23 || m > 59 || s > 59) return null;
  return 3600 * h + 60 * m + s;
}

_Stats _timetable(_Row data) {
  final periods = _rows(data['periods']);
  final classes = _rows(data['classes']);
  final changes = _rows(data['changes']);
  final slots = <int, ({int start, int end})>{};
  for (final row in periods ?? const <_Row>[]) {
    final id = _integer(row['DM']);
    final start = _seconds(row['KSSJ']), end = _seconds(row['JSSJ']);
    if (id == null || id < 1 || start == null || end == null || start >= end) {
      continue;
    }
    slots[id] = (start: start, end: end);
  }
  var resolved = 0;
  for (final row in classes ?? const <_Row>[]) {
    final first = _integer(row['KSJC']), last = _integer(row['JSJC']);
    if (first == null ||
        last == null ||
        last < first ||
        last - first >= slots.length) {
      continue;
    }
    final start = slots[first]?.start, end = slots[last]?.end;
    if (start == null || end == null || end <= start) continue;
    // A multi-period lesson may include breaks, but adjacent periods cannot overlap.
    var valid = true;
    for (var n = first; n < last; n++) {
      final current = slots[n], next = slots[n + 1];
      if (current == null || next == null || current.end > next.start) {
        valid = false;
        break;
      }
    }
    if (valid) resolved++;
  }
  final weekValid = data['week'] == null || (_integer(data['week']) ?? 0) > 0;
  final calendarValid = _row(data['calendar']) != null;
  final validPeriods =
      periods != null && periods.isNotEmpty && slots.length == periods.length;
  return {
    if (periods != null) 'periods': periods.length,
    'periodsValid': validPeriods,
    if (classes != null) 'classes': classes.length,
    'classTimesResolved': resolved,
    if (changes != null) 'changes': changes.length,
    'calendarAvailable': calendarValid,
    'weekValid': weekValid,
    'complete':
        classes != null && periods != null && calendarValid && changes != null,
    'ok':
        validPeriods &&
        classes != null &&
        resolved == classes.length &&
        weekValid &&
        (data['calendar'] == null || calendarValid) &&
        (data['changes'] == null || changes != null),
  };
}

_Stats _exams(_Row data) {
  final scheduled = _rows(data['exams']);
  final pending = _rows(data['pendingExams']);
  final summary = _rows(data['examSummary']);
  final warnings = data['warnings'];
  final summaryAvailable = summary != null && summary.isNotEmpty;
  var scheduledTotal = 0, pendingTotal = 0, countsValid = true;
  for (final row in summary ?? const <_Row>[]) {
    final a = _integer(row['YAPKSKC']), b = _integer(row['WAPKSKC']);
    if (a == null || b == null) {
      countsValid = false;
      break;
    }
    scheduledTotal += a;
    pendingTotal += b;
  }
  final checked = summaryAvailable && scheduled != null && pending != null;
  final agree =
      countsValid &&
      scheduledTotal == scheduled?.length &&
      pendingTotal == pending?.length;
  final pendingValid =
      pending != null &&
      pending.every(
        (row) => _text(row['KCM']) || _text(row['KCH']) || row['KCH'] is int,
      );
  return {
    if (scheduled != null) 'exams': scheduled.length,
    'pendingKnown': pending != null,
    if (pending != null) 'pendingExams': pending.length,
    if (summary != null) 'examSummary': summary.length,
    'summaryChecked': checked,
    if (checked) 'summaryMatches': agree,
    if (warnings is List) 'warnings': warnings.length,
    'complete': checked && warnings is List,
    'ok':
        scheduled != null &&
        pendingValid &&
        (data['examSummary'] == null || summary != null) &&
        (!summaryAvailable || agree) &&
        (warnings == null || warnings is List && warnings.isEmpty),
  };
}

_Stats _progress(_Row data) {
  final needed = _number(data['needed']), earned = _number(data['earned']);
  final enrolled = _number(data['enrolled']),
      remaining = _number(data['remaining']);
  final consistent =
      needed != null &&
      earned != null &&
      remaining != null &&
      (math.max(0, needed - earned) - remaining).abs() < 1e-7;
  return {
    'remainingConsistent': consistent,
    'complete': [needed, earned, enrolled, remaining].every((n) => n != null),
    'ok': consistent && enrolled != null,
  };
}

typedef _Key = ({String type, String courseId, String id});
typedef _Task = ({String title, BeijingTime deadline});

String? _id(Object? value) {
  if (value is int && value > 0 && value <= 9007199254740991) {
    return value.toString();
  }
  if (value is String && RegExp(r'^[1-9]\d*$').hasMatch(value)) return value;
  return null;
}

_Key? _key(_Row row) {
  final type = row['type'];
  final id = _id(row['id']), courseId = _id(row['course_id']);
  if (id == null ||
      courseId == null ||
      type is! String ||
      (type != 'exam' && type != 'homework')) {
    return null;
  }
  return (type: type, courseId: courseId, id: id);
}

class _TaskList {
  final List<_Row>? rows;
  final tasks = <_Key, _Task>{};
  var converted = 0;

  _TaskList(Object? value) : rows = _rows(value) {
    final seen = <_Key>{};
    for (final row in rows ?? const <_Row>[]) {
      final key = _key(row);
      final deadline = beijingDeadline(row['end_time']);
      if (deadline != null) converted++;
      if (key == null) continue;
      if (!seen.add(key)) {
        tasks.remove(key);
        continue;
      }
      if (deadline != null && _text(row['title'])) {
        tasks[key] = (title: row['title'] as String, deadline: deadline);
      }
    }
  }

  bool get valid => rows != null && tasks.length == rows!.length;
  _Stats get stats => {
    if (rows != null) 'courseTasks': rows!.length,
    'beijingDeadlines': converted,
    'uniqueValidTasks': tasks.length,
  };
}

_Stats _detail(_Row data, _TaskList source) {
  final task = _row(data['task']);
  final detail = _row(data['detail']);
  if (task == null || detail == null) return {'complete': false, 'ok': false};
  final key = _key(task);
  final end = beijingDeadline(task['end_time']);
  final due = beijingDeadline(
    detail['deadline'] ?? detail['end_time'] ?? task['end_time'],
  );
  final sourceMatch =
      key != null && source.tasks[key] == (title: task['title'], deadline: end);
  final files = _rows(detail['uploads']);
  final uploadsValid =
      files != null &&
      (key?.type != 'exam' || files.isEmpty) &&
      files.every(
        (file) =>
            _text(file['name']) &&
            (file['size'] == null || _integer(file['size']) != null) &&
            (file['allow_download'] == null || file['allow_download'] is bool),
      );
  final fieldsValid =
      (detail['description'] == null || detail['description'] is String) &&
      [
        'start_time',
        'end_time',
      ].every((k) => detail[k] == null || beijingDeadline(detail[k]) != null) &&
      [
        'is_closed',
        'submit_by_group',
      ].every((k) => detail[k] == null || detail[k] is bool) &&
      [
        'score_percentage',
        'submit_times',
        'user_submit_count',
      ].every((k) => detail[k] == null || _number(detail[k]) != null);
  return {
    'taskValid':
        key != null && _text(task['title']) && task['is_locked'] == false,
    'taskChecked': source.rows != null,
    if (source.rows != null) 'taskMatches': sourceMatch,
    'fieldsValid': fieldsValid,
    'deadlineMatches': due != null && due == end,
    if (files != null) 'uploads': files.length,
    'uploadsValid': uploadsValid,
    'complete': source.rows != null && files != null,
    'ok':
        key != null &&
        _text(task['title']) &&
        task['is_locked'] == false &&
        (source.rows == null || sourceMatch) &&
        fieldsValid &&
        uploadsValid &&
        due != null &&
        due == end,
  };
}
