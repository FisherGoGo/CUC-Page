import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/time/beijing.dart';

/// Lightweight LMS projection. A pending item never proves submission status.
final class PendingTask {
  const PendingTask._({
    required this.key,
    required this.courseId,
    required this.courseName,
    required this.title,
    required this.due,
    required this.quiz,
    required this.locked,
    required this.activityId,
  });

  final String key, courseId, courseName, title;
  final DateTime? due;
  final bool quiz, locked;
  final String? activityId;

  factory PendingTask.fromJson(Json row) {
    final title = field(row['title']);
    if (row['title'] is! String || title.isEmpty) {
      throw const FormatException('缺少任务名称');
    }
    final courseId = field(row['course_id']);
    final kind = field(row['type'], 'homework');
    final due = schoolTimestamp(row['end_time']);
    final id = field(row['id'], '$title/$due');
    return PendingTask._(
      key: '$kind/$courseId/$id',
      courseId: courseId,
      courseName: field(row['course_name']),
      title: title,
      due: due,
      quiz: kind == 'exam',
      locked: row['is_locked'] != false,
      activityId:
          (kind == 'homework' || kind == 'exam') &&
              RegExp(r'^[1-9]\d{0,19}$').hasMatch(id)
          ? id
          : null,
    );
  }
}
