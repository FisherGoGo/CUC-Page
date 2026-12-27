import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/courses/domain/course_match.dart';
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/shared/campus_data.dart';

sealed class AgendaEvent {
  const AgendaEvent(this.at);
  final int at;
}

final class ClassEvent extends AgendaEvent {
  ClassEvent(this.lesson) : super(lesson.start);
  final AccountLesson lesson;
}

final class ExamEvent extends AgendaEvent {
  ExamEvent(this.exam) : super(exam.start ?? -1);
  final ExamEntry exam;
}

final class DeadlineEvent extends AgendaEvent {
  DeadlineEvent(this.item) : super(item.due!.hour * 60 + item.due!.minute);
  final Assignment item;
}

final class FreePeriod extends AgendaEvent {
  const FreePeriod(super.at, this.minutes);
  final int minutes;
}

/// One clock reading drives the current class, end times and deadline cutoffs.
/// A gap is only shown when no other event falls inside the interval.
class DayAgenda {
  DayAgenda(CampusData data, this.selected, {required bool processed}) {
    final now = data.now;
    final today = dayIndex(now);
    minute = now.hour * 60 + now.minute;
    week = data.weekAt(selected);
    current = selected == today;
    final courseIds = <String>{};
    for (final l in week?.items ?? const <AccountLesson>[]) {
      if (l.day != selected) continue;
      final course = l.resolve(data.book);
      if (course != null) courseIds.add(course.id);
      events.add(ClassEvent(l));
      if (current && l.end <= minute) {
        passed.add(l);
      } else {
        pending.add(l);
      }
    }
    final otherDeadlines = <Assignment>[];
    for (final task in data.work) {
      final actionable =
          (data.tasks == null || task.pending) &&
          task.open(now) &&
          !task.expired(now);
      final handled = data.handled.contains(task.key);
      // A deadline belongs to the chosen date even after it passes, after
      // the site closes the assignment or after the user ticks it locally.
      if (task.day == selected) {
        if (actionable && !handled) {
          due.add(task);
        } else {
          otherDeadlines.add(task);
        }
        events.add(DeadlineEvent(task));
        continue;
      }
      if (!actionable ||
          handled != processed ||
          (task.day != null && task.day! < selected)) {
        continue;
      }
      if (courseIds.contains(task.courseId)) {
        related.add(task);
      } else if (current) {
        others.add(task);
      } else {
        continue;
      }
      upcomingWork.add(task);
    }
    // Keep chronological order within each group. On a busy day, a finished
    // morning task should not push the next deadline off the first screen.
    nextDeadline = due.firstOrNull;
    due.addAll(otherDeadlines);
    for (final exam in data.exams?.scheduled ?? const <ExamEntry>[]) {
      if (exam.day == selected) {
        events.add(ExamEvent(exam));
      } else if (current && (exam.day ?? -1) > today) {
        later.add(exam);
      }
    }
    // Keep an ongoing break useful after the previous class has ended. Do
    // not count elapsed minutes or infer a break before the first lesson.
    var end = current && passed.isNotEmpty ? minute : -1;
    for (final lesson in pending) {
      final start = lesson.start;
      if (end >= 0 &&
          start - end >= 45 &&
          !events.any(
            (e) =>
                e.at >= end && e.at < start ||
                e is ExamEvent &&
                    (e.at < 0 ||
                        e.at < end &&
                            (e.exam.end == null || e.exam.end! > end)),
          )) {
        events.add(FreePeriod(end, start - end));
      }
      if (lesson.end > end) end = lesson.end;
    }
    events.sort((a, b) => a.at.compareTo(b.at));
    following = current && next == null && week != null
        ? _followingClass(data, today)
        : null;
  }

  // Look past a free weekend, but never skip an unsynchronised week.
  static AccountLesson? _followingClass(CampusData data, int today) {
    for (int day = today + 1; day <= today + 7; day++) {
      final week = data.weekAt(day);
      if (week == null) break;
      final first = week.items.where((l) => l.day == day).firstOrNull;
      if (first != null) return first;
    }
    return null;
  }

  final int selected;
  late final bool current;
  late final int minute;
  late final AccountWeek? week;
  late final AccountLesson? following;
  late final Assignment? nextDeadline;
  final events = <AgendaEvent>[];
  final passed = <AccountLesson>[], pending = <AccountLesson>[];
  final due = <Assignment>[], related = <Assignment>[], others = <Assignment>[];
  final upcomingWork = <Assignment>[];
  final later = <ExamEntry>[];

  AccountLesson? get next => pending.firstOrNull;
  String? get upcoming {
    final lesson = next;
    if (!current || lesson == null) return null;
    return lesson.start <= minute
        ? '正在上课 · 距下课 ${duration(lesson.end - minute)}'
        : '${duration(lesson.start - minute)}后上课';
  }
}
