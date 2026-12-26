import 'package:cuc_page/core/time/calendar.dart';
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
    for (final l in week?.items ?? const <AccountLesson>[]) {
      if (l.day != selected) continue;
      if (current && l.end <= minute) {
        passed.add(l);
      } else {
        pending.add(l);
        events.add(ClassEvent(l));
      }
    }
    for (final task in data.work) {
      if (!task.open(now) || task.expired(now)) continue;
      if (task.day == selected) {
        events.add(DeadlineEvent(task));
      } else if (data.handled.contains(task.key) == processed) {
        others.add(task);
      }
    }
    for (final exam in data.exams?.scheduled ?? const <ExamEntry>[]) {
      if (exam.day == selected) {
        events.add(ExamEvent(exam));
      } else if ((exam.day ?? -1) > today) {
        later.add(exam);
      }
    }
    for (int i = 1; i < pending.length; i++) {
      final end = pending[i - 1].end, start = pending[i].start;
      if (start - end >= 45 &&
          !events.any((e) => e.at >= end && e.at < start)) {
        events.add(FreePeriod(end, start - end));
      }
    }
    events.sort((a, b) => a.at.compareTo(b.at));
    tomorrow = data
        .weekAt(today + 1)
        ?.items
        .where((l) => l.day == today + 1)
        .firstOrNull;
  }
  final int selected;
  late final bool current;
  late final int minute;
  late final AccountWeek? week;
  late final AccountLesson? tomorrow;
  final events = <AgendaEvent>[];
  final passed = <AccountLesson>[], pending = <AccountLesson>[];
  final others = <Assignment>[];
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
