import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';

/// Rows for today and tomorrow already have a heading in grouped lists.
/// Keep the full date available to screen readers even when the year is hidden.
extension AssignmentDeadline on Assignment {
  String listDeadline(int today, {bool grouped = false}) {
    final at = due;
    if (at == null) return '时间待定';
    final d = day!;
    final delta = d - today;
    if (grouped && (delta == 0 || delta == 1)) return clock(at);
    final prefix = switch (delta) {
      -1 || 0 || 1 => dayLabel(d, today),
      > 1 when grouped && d < monday(today) + 7 => '周${weekName(d)}',
      _ when delta.abs() > 183 => '${at.year}/${compactDay(d)}',
      _ => compactDay(d),
    };
    return '$prefix ${clock(at)}';
  }

  String get spokenDeadline {
    final at = due;
    return at == null
        ? '截止时间待定'
        : '${at.year}年${dayName(day!)} ${clock(at)} 截止';
  }
}
