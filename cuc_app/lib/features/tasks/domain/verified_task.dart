import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/time/beijing.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/domain/pending_task.dart';

/// Transient result of an explicit check. Never promotes a personal count to
/// a group submission verdict, and never modifies a local completion mark.
final class VerifiedTask {
  const VerifiedTask._(this.work, this.count, this.limit, this.starts);

  final LmsWork work;
  final int? count, limit;
  final DateTime? starts;

  factory VerifiedTask.read(Assignment expected, Json source) {
    final task = source['task'], detail = source['detail'];
    if (task is! Json ||
        detail is! Json ||
        !expected.pending ||
        expected.locked) {
      throw const FormatException('任务详情不可用');
    }
    final fresh = PendingTask.fromJson(task);
    final deadline = detail['deadline'];
    if (fresh.key != expected.key ||
        fresh.title != expected.title ||
        fresh.activityId == null ||
        fresh.activityId != expected.activityId ||
        fresh.locked ||
        fresh.due != expected.due ||
        (deadline != null && schoolTimestamp(deadline) != expected.due)) {
      throw const FormatException('任务信息已变化');
    }
    final work = LmsWork.fromJson({
      ...detail,
      'id': fresh.activityId,
      'title': fresh.title,
    });
    if (work.restricted) throw const FormatException('任务受限');
    int? count(Object? value) {
      if (value is! int && value is! String) return null;
      final n = int.tryParse('$value');
      return n != null && n >= 0 ? n : null;
    }

    return VerifiedTask._(
      work,
      count(detail['user_submit_count']),
      count(detail['submit_times']),
      schoolTimestamp(detail['start_time']),
    );
  }
}
