import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/academic/domain/audit_snapshot.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/features/services/application/service_directory.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/shared/campus_data.dart';

enum SearchCategory {
  all('全部'),
  tasks('作业'),
  files('资料'),
  lessons('课表'),
  courses('课程'),
  exams('考试'),
  groups('学分'),
  services('校园');

  const SearchCategory(this.label);
  final String label;
}

String _dateTerms(int day, int today) => joined([
  compactDay(day),
  fullDay(day),
  dayLabel(day, today),
  if (day == today + 2) '后天',
  if (monday(day) == monday(today)) '本周 这周',
  if (monday(day) == monday(today) + 7) '下周',
]);

/// Hits contain typed destinations only. They are scoped to this search,
/// never stored on disk and do not hold a widget or a navigation callback.
sealed class SearchHit {
  SearchHit(this.title, this.subtitle, {String terms = ''})
    : _title = title.toLowerCase(),
      _terms = '$title $subtitle $terms'.toLowerCase();
  final String title, subtitle, _title, _terms;
  SearchCategory get category => switch (this) {
    TaskHit() => SearchCategory.tasks,
    MaterialHit() => SearchCategory.files,
    LessonHit() => SearchCategory.lessons,
    CourseHit() => SearchCategory.courses,
    ExamHit() => SearchCategory.exams,
    GroupHit() => SearchCategory.groups,
    ServiceHit() => SearchCategory.services,
  };
}

final class TaskHit extends SearchHit {
  TaskHit(this.task, int today)
    : super(
        task.title,
        joined([task.kind, shortTitle(task.course), task.deadline(today)]),
        terms: joined([
          '任务',
          courseSearchTerms(task.course),
          if (task.pending) '待办',
          if (task.day case final d?) _dateTerms(d, today),
          if (!task.locked && task.files.isNotEmpty) '附件',
          if (!task.locked)
            for (final file in task.files) file.name,
        ]),
      );
  final Assignment task;
}

final class CourseHit extends SearchHit {
  CourseHit(this.course)
    : super(
        splitTitle(course.name).$2,
        joined(['本学期课程', course.teacher]),
        terms: '${course.code} ${courseSearchTerms(course.name)}',
      );
  final LmsCourse course;
}

final class MaterialHit extends SearchHit {
  MaterialHit(this.course, this.file)
    : super(
        file.name,
        joined(['课程资料', shortTitle(course.name), file.section]),
        terms: joined(['课件', file.activity, courseSearchTerms(course.name)]),
      );
  final LmsCourse course;
  final LmsFile file;
}

final class ExamHit extends SearchHit {
  ExamHit(this.exam, int today)
    : super(
        exam.title,
        joined([exam.pending ? '待排考试' : '考试', exam.when, exam.room]),
        terms: joined([
          exam.code,
          courseSearchTerms(exam.title),
          if (exam.day case final d?) _dateTerms(d, today),
        ]),
      );
  final ExamEntry exam;
}

final class LessonHit extends SearchHit {
  LessonHit(this.lesson, int today)
    : super(
        splitTitle(lesson.label).$2,
        joined([
          fullDay(lesson.day),
          lesson.hours,
          lesson.room,
          lesson.teacher,
        ]),
        terms:
            '课表 ${courseSearchTerms(lesson.label)} ${_dateTerms(lesson.day, today)}',
      );
  final AccountLesson lesson;
}

final class GroupHit extends SearchHit {
  GroupHit(this.data, this.node) : super(node.name, '课程组 · ${node.status}');
  final AuditSnapshot data;
  final AuditNode node;
}

final class ServiceHit extends SearchHit {
  ServiceHit(this.entry)
    : super(entry.title, entry.subtitle, terms: '校园服务 ${entry.keywords}');
  final ServiceEntry entry;
}

typedef SearchOverview = ({List<SearchHit> hits, int hiddenLessons});

final class CampusSearch {
  CampusSearch(CampusData data) : _items = List.unmodifiable(_collect(data));
  static Iterable<SearchHit> _collect(CampusData data) sync* {
    final now = data.now;
    final today = dayIndex(now), minute = now.hour * 60 + now.minute;
    final finished = <SearchHit>[], otherOpen = <TaskHit>[];
    for (final item in data.work) {
      final hit = TaskHit(item, today);
      if (!item.open(now) || item.expired(now)) {
        finished.add(hit);
      } else if (!item.pending) {
        otherOpen.add(hit);
      } else {
        yield hit;
      }
    }
    for (final c in data.catalog) {
      yield CourseHit(c);
    }
    yield* otherOpen;
    for (final exam in data.exams?.scheduled ?? const <ExamEntry>[]) {
      final hit = ExamHit(exam, today);
      if ((exam.day ?? today) < today) {
        finished.add(hit);
      } else {
        yield hit;
      }
    }
    for (final exam in data.exams?.pending ?? const <ExamEntry>[]) {
      yield ExamHit(exam, today);
    }
    final pastLessons = <LessonHit>[];
    for (final w in data.calendar) {
      for (final lesson in w.items) {
        final hit = LessonHit(lesson, today);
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
    for (final c in data.catalog) {
      for (final f in c.resources ?? const <LmsFile>[]) {
        yield MaterialHit(c, f);
      }
    }
    for (final service in serviceDirectory) {
      yield ServiceHit(service);
    }
    yield* finished.reversed;
    yield* pastLessons.reversed;
  }

  final List<SearchHit> _items;

  /// Within an unambiguous course query show just the nearest meeting and
  /// leave the chronological list intact in the timetable category. Queries
  /// containing rooms or dates still show every matching occurrence.
  SearchOverview overview(
    String query, {
    SearchCategory category = SearchCategory.all,
  }) {
    final hits = find(query, category: category);
    final text = query.trim().toLowerCase();
    if (category != SearchCategory.all || text.isEmpty) {
      return (hits: hits, hiddenLessons: 0);
    }
    final courses = hits.whereType<CourseHit>().toList();
    final lessons = hits.whereType<LessonHit>().toList();
    if (courses.length != 1 || lessons.length < 2) {
      return (hits: hits, hiddenLessons: 0);
    }
    final course = courses.single;
    final name = courseSearchTerms(course.course.name).toLowerCase();
    if (!text.split(RegExp(r'\s+')).every((q) => name.contains(_token(q))) ||
        lessons.any((h) => shortTitle(h.title) != shortTitle(course.title))) {
      return (hits: hits, hiddenLessons: 0);
    }
    final preview = <SearchHit>[
      course,
      lessons.first,
      for (final hit in hits)
        if (hit is TaskHit && hit.task.pending) hit,
      ...hits.whereType<ExamHit>(),
      ...hits.whereType<MaterialHit>(),
    ];
    return (
      hits: [
        ...preview,
        ...hits.where((hit) => hit is! LessonHit && !preview.contains(hit)),
      ],
      hiddenLessons: lessons.length - 1,
    );
  }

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
  List<SearchHit> find(
    String query, {
    SearchCategory category = SearchCategory.all,
  }) {
    final text = query.trim().toLowerCase();
    final items = category == SearchCategory.all
        ? _items
        : _items.where((hit) => hit.category == category);
    if (text.isEmpty) {
      return category == SearchCategory.all ? _items : items.toList();
    }
    final tokens = text.split(RegExp(r'\s+')).map(_token).toList();
    final exact = <SearchHit>[], titles = <SearchHit>[], other = <SearchHit>[];
    for (final item in items) {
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
