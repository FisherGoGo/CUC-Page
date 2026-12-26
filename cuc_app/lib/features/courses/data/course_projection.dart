import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/data/retained_rows.dart';
import 'package:cuc_page/core/sync/dataset.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';

/// Visibility of assignments, resources and attachments is always decided by
/// the new read. Keep only the user's attendance and grading breakdown.
Projection<CourseBook> projectCourses(
  Json raw,
  ReadContext<CourseBook> context,
) {
  final courses = requireRows(raw['courses']);
  final partial = courses.any(hasWarnings);
  Json? updated;
  if (partial) {
    final old = {
      if (context.saved case final saved?)
        for (final row in requireRows(saved['courses'])) field(row['id']): row,
    };
    String term(Json row) {
      final semester = row['semester'];
      return semester is Json ? field(semester['id']) : '';
    }

    Json merge(Json course) {
      if (!hasWarnings(course)) return course;
      final prior = old[field(course['id'])];
      final match =
          prior != null &&
          prior['name'] == course['name'] &&
          term(course).isNotEmpty &&
          term(prior) == term(course);
      var next = course;
      for (final key in const ['attendance', 'grading']) {
        next = retainRows(
          current: next,
          previous: match ? prior : null,
          key: key,
          lastRead: context.lastRead,
          now: context.instant,
        );
      }
      return next;
    }

    updated = {...raw, 'courses': courses.map(merge).toList()};
  }
  return Projection(
    CourseBook.fromJson(updated ?? raw, allowEmpty: true),
    partial: partial,
    cacheOverride: updated,
  );
}
