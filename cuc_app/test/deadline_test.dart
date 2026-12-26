import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/presentation/deadline.dart';
import 'package:flutter_test/flutter_test.dart';

Assignment item(DateTime? due) => Assignment(
  key: 'a',
  courseId: 'c',
  course: '课程',
  title: '作业',
  due: due,
  closed: false,
  locked: false,
);
void main() {
  final today = dayIndex(DateTime.utc(2026, 12, 22));
  Assignment december(int day) => item(DateTime.utc(2026, 12, day, 23, 59));
  test(
    'compact labels keep relative days and do not duplicate group headers',
    () {
      expect(december(21).listDeadline(today), '昨天 23:59');
      expect(december(22).listDeadline(today), '今天 23:59');
      expect(december(23).listDeadline(today), '明天 23:59');
      expect(december(23).listDeadline(today, grouped: true), '23:59');
      expect(december(25).listDeadline(today, grouped: true), '周五 23:59');
      expect(december(29).listDeadline(today, grouped: true), '12/29 23:59');
      expect(december(31).listDeadline(today), '12/31 23:59');
      expect(item(null).listDeadline(today), '时间待定');
    },
  );
  test(
    'accessible dates and distant years remain unambiguous over New Year',
    () {
      final due = item(DateTime.utc(2027, 1, 2, 8, 5));
      expect(due.listDeadline(today), '1/2 08:05');
      expect(due.spokenDeadline, '2027年1月2日 08:05 截止');
      expect(due.deadline(today), '1月2日 08:05');
      expect(
        item(DateTime.utc(2025, 12, 22, 18)).listDeadline(today),
        '2025/12/22 18:00',
      );
      expect(item(null).spokenDeadline, '截止时间待定');
    },
  );
}
