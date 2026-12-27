import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/shared/campus_data.dart';

/// Mark only known events. Timetable coverage and task coverage are independent.
class WeekSummary {
  WeekSummary(CampusData data, AccountWeek week) {
    final now = data.now;
    for (final l in week.items) {
      _classes[l.day] = (_classes[l.day] ?? 0) + 1;
    }
    for (final item in data.work) {
      final day = item.day;
      if (day == null ||
          day < week.first ||
          day > week.first + 6 ||
          data.tasks != null && !item.pending ||
          data.handled.contains(item.key) ||
          !item.open(now) ||
          item.expired(now)) {
        continue;
      }
      _due[day] = (_due[day] ?? 0) + 1;
    }
    for (final exam in data.exams?.scheduled ?? const <ExamEntry>[]) {
      final day = exam.day;
      if (day != null && day >= week.first && day <= week.first + 6) {
        _tests[day] = (_tests[day] ?? 0) + 1;
      }
    }
  }

  final _classes = <int, int>{}, _due = <int, int>{}, _tests = <int, int>{};
  (int, int, int) counts(int day) =>
      (_classes[day] ?? 0, _due[day] ?? 0, _tests[day] ?? 0);

  String label(int day) {
    final (lessons, deadlines, exams) = counts(day);
    return [
      fullDay(day),
      if (lessons > 0) '$lessons 次课',
      if (deadlines > 0) '$deadlines 项待办截止',
      if (exams > 0) '$exams 场考试',
    ].join('，');
  }
}
