import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/tasks/domain/pending_task.dart';

class Assignment {
  const Assignment({
    required this.key,
    required this.courseId,
    required this.course,
    required this.title,
    required this.due,
    required this.closed,
    required this.locked,
    this.quiz = false,
    this.pending = false,
    this.activityId,
    this.files = const [],
    this.filesUnavailable = false,
    this.description = '',
    this.group,
  });
  final String key, courseId, course, title, description;
  final DateTime? due;
  final bool? closed, group;
  final bool locked, quiz, pending, filesUnavailable;
  final String? activityId;
  final List<LmsFile> files;
  int? get day => due == null ? null : dayIndex(due!);
  String get kind => quiz ? '测验' : '作业';
  String deadline(int today) =>
      due == null ? '截止时间待定' : '${dayLabel(day!, today)} ${clock(due!)}';
  bool expired(DateTime now) => due != null && due!.isBefore(now);
  bool open(DateTime now) => !(closed ?? expired(now));
}

/// Only the source can mark homework closed. In its absence (e.g. a quiz),
/// use its deadline for ordering/filtering, never infer a submission.
List<Assignment> assignments(CourseBook? book, List<PendingTask>? pending) {
  final result = <String, Assignment>{};
  final catalog = <String, LmsCourse>{};
  for (final c in book?.courses ?? const <LmsCourse>[]) {
    catalog[c.id] = c;
    for (final h in c.homeworks ?? const <LmsWork>[]) {
      final key = 'homework/${c.id}/${h.id}';
      result[key] = Assignment(
        key: key,
        courseId: c.id,
        course: c.name,
        title: h.title,
        due: h.due,
        closed: h.closed,
        locked: h.restricted,
        description: h.restricted ? '' : h.description,
        activityId: h.id,
        files: h.restricted ? const [] : h.files,
        filesUnavailable: !h.restricted && h.filesUnavailable,
        group: h.byGroup,
      );
    }
  }
  for (final r in pending ?? const <PendingTask>[]) {
    final id = r.courseId;
    final title = r.title;
    final due = r.due;
    final key = r.key;
    final old = result[key];
    final same =
        old != null && old.title == title && old.due == due && due != null;
    final locked = r.locked || (same && old.locked);
    result[key] = Assignment(
      key: key,
      courseId: id,
      course: catalog[id]?.name ?? r.courseName,
      title: title,
      due: due,
      closed: same ? old.closed : null,
      locked: locked,
      pending: true,
      activityId: r.activityId,
      files: same && !locked ? old.files : const [],
      filesUnavailable: same && !locked && old.filesUnavailable,
      quiz: r.quiz,
      description: same && !locked ? old.description : '',
      group: same && !locked ? old.group : null,
    );
  }
  final sorted = result.values.toList()
    ..sort((a, b) {
      final order = (a.due ?? DateTime.utc(9999)).compareTo(
        b.due ?? DateTime.utc(9999),
      );
      return order != 0 ? order : a.key.compareTo(b.key);
    });
  return List.unmodifiable(sorted);
}
