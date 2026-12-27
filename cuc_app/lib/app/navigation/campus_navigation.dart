import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:cuc_page/features/academic/application/study_controller.dart';
import 'package:cuc_page/features/schedule/application/day_selection.dart';
import 'package:cuc_page/features/schedule/application/schedule_controller.dart';
import 'package:cuc_page/features/services/application/services_controller.dart';
import 'package:cuc_page/features/tasks/application/task_controller.dart';
import 'package:cuc_page/features/today/application/today_controller.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Single source of order, labels, icons, shortcuts and default pages.
enum CampusSection {
  today('今天', Icons.wb_sunny_outlined, LogicalKeyboardKey.digit1),
  schedule('课表', Icons.calendar_month_outlined, LogicalKeyboardKey.digit2),
  tasks('作业', Icons.assignment_outlined, LogicalKeyboardKey.digit3),
  study('学业', Icons.school_outlined, LogicalKeyboardKey.digit4),
  services('校园', Icons.apps_rounded, LogicalKeyboardKey.digit5);

  const CampusSection(this.label, this.icon, this.shortcut);
  final String label;
  final IconData icon;
  final LogicalKeyboardKey shortcut;

  CampusRoute root(DateTime now, {AppPreferences? preferences}) =>
      switch (this) {
        today => TodayRoute(),
        schedule => ScheduleRoute(),
        tasks => TasksRoute(TaskController(now: now, preferences: preferences)),
        study => StudyRoute(
          StudyController(courses: !(preferences?.studyProgress ?? false)),
        ),
        services => ServicesRoute(),
      };
}

sealed class CampusRoute {
  CampusSection get section;
  ChangeNotifier get controller;
  DaySelection? get calendar => null;
}

final class TodayRoute extends CampusRoute {
  @override
  CampusSection get section => CampusSection.today;
  @override
  final TodayController controller = TodayController();
  @override
  DaySelection get calendar => controller;
}

final class ScheduleRoute extends CampusRoute {
  ScheduleRoute([ScheduleController? state])
    : controller = state ?? ScheduleController();
  @override
  CampusSection get section => CampusSection.schedule;
  @override
  final ScheduleController controller;
  @override
  DaySelection? get calendar => controller.exams ? null : controller;
}

final class TasksRoute extends CampusRoute {
  TasksRoute(this.controller);
  @override
  CampusSection get section => CampusSection.tasks;
  @override
  final TaskController controller;
}

final class StudyRoute extends CampusRoute {
  StudyRoute([StudyController? state])
    : controller = state ?? StudyController();
  @override
  CampusSection get section => CampusSection.study;
  @override
  final StudyController controller;
}

final class ServicesRoute extends CampusRoute {
  ServicesRoute([ServicesController? state])
    : controller = state ?? ServicesController();
  @override
  CampusSection get section => CampusSection.services;
  @override
  final ServicesController controller;
}

/// Explicit tab switches reset the flow. Following a link instead preserves
/// the exact controller of each source, including week and active filters.
final class CampusNavigation extends ChangeNotifier {
  final _stack = <CampusRoute>[TodayRoute()];
  CampusRoute get current => _stack.last;
  int _direction = 1;
  int get direction => _direction;
  bool get linked => _stack.length > 1;
  CampusSection? get previous =>
      linked ? _stack[_stack.length - 2].section : null;
  bool get atHome =>
      !linked &&
      switch (current) {
        TodayRoute(:final controller) => controller.followsClock,
        _ => false,
      };

  void open(CampusRoute route, {bool link = true}) {
    _direction = route.section.index >= current.section.index ? 1 : -1;
    if (!link) _clear();
    _stack.add(route);
    notifyListeners();
  }

  void select(
    CampusSection section,
    DateTime now, {
    AppPreferences? preferences,
  }) => open(section.root(now, preferences: preferences), link: false);

  void back({required bool wide, required bool lessonPane}) {
    if (linked) {
      final last = _stack.removeLast();
      _direction = current.section.index <= last.section.index ? -1 : 1;
      last.controller.dispose();
      notifyListeners();
      return;
    }
    switch (current) {
      case TasksRoute(:final controller) when wide && controller.pickedTask:
        controller.closeDetail();
      case StudyRoute(:final controller)
          when !wide && controller.courseId != null:
        controller.selectCourse(null);
      case ServicesRoute(:final controller) when controller.selected != null:
        controller.select(null);
      case ScheduleRoute(:final controller) when controller.exams:
        controller.setExams(false);
      case ScheduleRoute(:final controller)
          when lessonPane && controller.pickedLesson:
        controller.closeLesson();
      default:
        if (!atHome) open(TodayRoute(), link: false);
    }
  }

  void _clear() {
    for (final view in _stack) {
      view.controller.dispose();
    }
    _stack.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }
}
