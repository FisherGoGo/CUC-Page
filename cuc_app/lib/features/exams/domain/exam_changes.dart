import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';

/// Match unchanged rows first, including repeated exams of the same subject.
Map<String, String> examChanges(
  ExamSchedule before,
  ExamSchedule after,
  int today,
) {
  if (before.partial || after.partial || before.term != after.term) return {};
  String details(ExamEntry r) => joined([r.dateLabel, r.summary]);
  final a = before.scheduled.toList();
  final b = after.scheduled.toList();
  for (final x in b.toList()) {
    final i = a.indexWhere(
      (y) => x.identity == y.identity && details(x) == details(y),
    );
    if (i >= 0) {
      a.removeAt(i);
      b.remove(x);
    }
  }
  final result = <String, String>{};
  for (final x in b) {
    final i = a.indexWhere((y) => x.identity == y.identity);
    final prior = i < 0 ? null : a.removeAt(i);
    if ((x.day ?? today) < today) continue;
    final change = prior == null ? '新增考试' : '考试变更';
    final old = prior == null ? '' : '${details(prior)} → ';
    result['${x.identity}/${x.dateLabel}'] =
        '${x.title} · $change\n$old${details(x)}';
  }
  for (final x in a) {
    if ((x.day ?? today) >= today) {
      result['${x.identity}/${x.dateLabel}'] =
          '${x.title} · 原考试安排已移除\n${details(x)}';
    }
  }
  return result;
}
