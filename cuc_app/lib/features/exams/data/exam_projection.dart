import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/data/retained_rows.dart';
import 'package:cuc_page/core/sync/dataset.dart';
import 'package:cuc_page/features/exams/domain/exam_changes.dart';
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';

Projection<ExamSchedule> projectExams(
  Json raw,
  ReadContext<ExamSchedule> context,
) {
  final previous = context.previous;
  final term = raw['term'];
  final id = field(term is Json ? term['id'] : term);
  final sameTerm = id.isNotEmpty && id == previous?.term;
  final confirmed = requireRows(raw['exams']);
  // A fresh exam time takes precedence over any older pending entry.
  final updated = retainRows(
    current: raw,
    previous: sameTerm ? context.saved : null,
    key: 'pendingExams',
    lastRead: context.lastRead,
    now: context.instant,
    include: (row) => !confirmed.any((item) {
      final code = field(row['KCH']);
      if (code.isNotEmpty && field(item['KCH']).isNotEmpty) {
        return code == field(item['KCH']);
      }
      return field(row['KCM']) == field(item['KCM']);
    }),
  );
  final next = ExamSchedule.fromJson(updated);
  return Projection(
    next,
    partial: next.partial,
    cacheOverride: updated,
    changes: previous == null
        ? const {}
        : examChanges(previous, next, context.today),
  );
}
