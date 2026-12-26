import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/academic/domain/audit_snapshot.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/shared/campus_data.dart';

/// Hits contain typed destinations only. They are scoped to this search,
/// never stored on disk and do not hold a widget or a navigation callback.
sealed class SearchHit {
  SearchHit(this.title, this.subtitle, {String terms = ''})
    : _title = title.toLowerCase(),
      _terms = '$title $subtitle $terms'.toLowerCase();
  final String title, subtitle, _title, _terms;
}

final class TaskHit extends SearchHit {
  TaskHit(this.task, int today)
    : super(
        task.title,
        joined([task.kind, task.course, task.deadline(today)]),
        terms: joined(['任务', if (task.day case final d?) compactDay(d)]),
      );
  final Assignment task;
}

final class CourseHit extends SearchHit {
  CourseHit(this.course)
    : super(course.name, joined(['本学期课程', course.teacher]), terms: course.code);
  final LmsCourse course;
}

final class ExamHit extends SearchHit {
  ExamHit(this.exam)
    : super(
        exam.title,
        joined([exam.pending ? '待排考试' : '考试', exam.when, exam.room]),
        terms: joined([exam.code, if (exam.day case final d?) compactDay(d)]),
      );
  final ExamEntry exam;
}

final class LessonHit extends SearchHit {
  LessonHit(this.lesson)
    : super(
        lesson.label,
        joined([
          fullDay(lesson.day),
          lesson.hours,
          lesson.room,
          lesson.teacher,
        ]),
        terms: '课表 ${compactDay(lesson.day)}',
      );
  final AccountLesson lesson;
}

final class GroupHit extends SearchHit {
  GroupHit(this.data, this.node) : super(node.name, '课程组 · ${node.status}');
  final AuditSnapshot data;
  final AuditNode node;
}

final class CampusSearch {
  CampusSearch(CampusData data) : _items = List.unmodifiable(_collect(data));
  static Iterable<SearchHit> _collect(CampusData data) sync* {
    final now = data.now;
    final today = dayIndex(now), minute = now.hour * 60 + now.minute;
    final finished = <SearchHit>[];
    for (final item in data.work) {
      final hit = TaskHit(item, today);
      if (!item.open(now) || item.expired(now)) {
        finished.add(hit);
      } else {
        yield hit;
      }
    }
    for (final c in data.catalog) {
      yield CourseHit(c);
    }
    for (final exam in data.exams?.scheduled ?? const <ExamEntry>[]) {
      final hit = ExamHit(exam);
      if ((exam.day ?? today) < today) {
        finished.add(hit);
      } else {
        yield hit;
      }
    }
    for (final exam in data.exams?.pending ?? const <ExamEntry>[]) {
      yield ExamHit(exam);
    }
    final pastLessons = <LessonHit>[];
    for (final w in data.calendar) {
      for (final lesson in w.items) {
        final hit = LessonHit(lesson);
        if (lesson.day < today || lesson.day == today && lesson.end <= minute) {
          pastLessons.add(hit);
        } else {
          yield hit;
        }
      }
    }
    if (data.audit case final audit?) {
      for (final node in audit.nodes) {
        yield GroupHit(audit, node);
      }
    }
    yield* finished.reversed;
    yield* pastLessons.reversed;
  }

  final List<SearchHit> _items;

  // A date or a classroom like 301 should not match the middle of
  // a course number. Long student-entered course codes still allow prefixes.
  static Pattern _token(String text) {
    if (RegExp(r'^(?:\d{1,3}|\d{1,2}/\d{1,2})$').hasMatch(text)) {
      return RegExp('(?<![0-9])$text(?![0-9])');
    }
    return text;
  }

  /// Rank exact and title matches before metadata, preserving the order above
  /// inside each group. All space-separated tokens must match the same row.
  List<SearchHit> find(String query) {
    final text = query.trim().toLowerCase();
    if (text.isEmpty) return _items;
    final tokens = text.split(RegExp(r'\s+')).map(_token).toList();
    final exact = <SearchHit>[], titles = <SearchHit>[], other = <SearchHit>[];
    for (final item in _items) {
      if (item._title == text) {
        exact.add(item);
      } else if (tokens.every(item._title.contains)) {
        titles.add(item);
      } else if (tokens.every(item._terms.contains)) {
        other.add(item);
      }
    }
    return [...exact, ...titles, ...other];
  }
}
