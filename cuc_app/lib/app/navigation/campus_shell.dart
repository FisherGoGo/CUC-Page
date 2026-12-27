import 'dart:async';

import 'package:cuc_page/app/navigation/campus_bar.dart';
import 'package:cuc_page/app/navigation/campus_header.dart';
import 'package:cuc_page/app/navigation/campus_navigation.dart';
import 'package:cuc_page/app/sync/campus_sync.dart';
import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/academic/application/study_controller.dart';
import 'package:cuc_page/features/academic/presentation/group_details.dart';
import 'package:cuc_page/features/academic/presentation/study_page.dart';
import 'package:cuc_page/features/courses/presentation/course_files.dart';
import 'package:cuc_page/features/exams/presentation/exam_list.dart';
import 'package:cuc_page/features/schedule/application/schedule_controller.dart';
import 'package:cuc_page/features/schedule/presentation/lesson_detail.dart';
import 'package:cuc_page/features/schedule/presentation/schedule_page.dart';
import 'package:cuc_page/features/search/application/campus_search.dart';
import 'package:cuc_page/features/search/presentation/search_panel.dart';
import 'package:cuc_page/features/services/application/services_controller.dart';
import 'package:cuc_page/features/services/presentation/school_link.dart';
import 'package:cuc_page/features/services/presentation/services_page.dart';
import 'package:cuc_page/features/tasks/application/task_controller.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/presentation/task_detail.dart';
import 'package:cuc_page/features/tasks/presentation/tasks_page.dart';
import 'package:cuc_page/features/today/presentation/today_page.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class CampusShell extends StatelessWidget {
  const CampusShell({super.key, required this.sync, required this.onAccount});
  final CampusSync sync;
  final VoidCallback onAccount;
  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final w = media.size.width;
    final increase = w >= 1180
        ? 1.13
        : w >= 400 && w < 850
        ? 1.15
        : w >= 370 && w < 850
        ? 1.07
        : 1.0;
    final data = media.textScaler.scale(16) == 16
        ? media.copyWith(textScaler: TextScaler.linear(increase))
        : media;
    return MediaQuery(data: data, child: _ShellBody(sync, onAccount));
  }
}

class _ShellBody extends StatefulWidget {
  const _ShellBody(this.sync, this.onAccount);
  final CampusSync sync;
  final VoidCallback onAccount;
  @override
  State<_ShellBody> createState() => _ShellBodyState();
}

class _ShellBodyState extends State<_ShellBody> with WidgetsBindingObserver {
  final nav = CampusNavigation();
  Timer? _timer;
  final _navigation = FocusNode(debugLabel: 'CUC navigation');
  CampusSync get sync => widget.sync;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tick();
  }

  void _tick() {
    _timer?.cancel();
    if (sync.previewTime != null) return;
    final n = sync.now;
    _timer = Timer(
      Duration(milliseconds: 60000 - n.second * 1000 - n.millisecond),
      () {
        setState(() {});
        _tick();
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {});
      _tick();
    } else {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _navigation.dispose();
    nav.dispose();
    super.dispose();
  }

  void _switch(CampusSection section) {
    _navigation.requestFocus();
    nav.select(section, sync.now, preferences: context.preferences);
  }

  void _back() {
    _navigation.requestFocus();
    nav.back(wide: context.wide, lessonPane: context.showLessonPane);
  }

  void _course(String id) =>
      nav.open(StudyRoute(StudyController(courseId: id)));
  void _tasks({String? courseId, Assignment? task, int? dueDay}) => nav.open(
    TasksRoute(
      TaskController(
        now: sync.now,
        courseId: courseId,
        task: task,
        dueDay: dueDay,
        preferences: context.preferences,
      ),
    ),
  );
  void _task(Assignment item) {
    if (context.wide) {
      _tasks(task: item);
    } else {
      showTask(context, sync, item);
    }
  }

  void _rooms(int day, ({int start, int end}) gap) => nav.open(
    ServicesRoute(
      ServicesController(selected: SchoolService.rooms, day: day, gap: gap),
    ),
  );

  void _exams() => nav.open(ScheduleRoute(ScheduleController(exams: true)));

  Future<void> _search() async {
    final hit = await searchCampus(context, sync);
    if (!mounted || hit == null) return;
    _navigation.requestFocus();
    switch (hit) {
      case ServiceHit(:final entry):
        if (entry.external) {
          await openSchool(context, sync, entry.service);
        } else {
          nav.open(ServicesRoute(ServicesController(selected: entry.service)));
        }
      case TaskHit(:final task):
        _task(task);
      case CourseHit(:final course):
        _course(course.id);
      case MaterialHit(:final course, :final file):
        showMaterial(context, sync, course, file);
      case ExamHit(:final exam):
        showExam(context, exam);
      case GroupHit(:final data, :final node):
        showGroupDetails(context, sync, data, node);
      case LessonHit(:final lesson):
        nav.open(ScheduleRoute(ScheduleController(lesson: lesson)));
        if (!context.showLessonPane) {
          showLessonSheet(
            context,
            sync,
            lesson,
            onCourse: _course,
            onTask: _task,
          );
        }
    }
  }

  Widget _page(CampusRoute route) => switch (route) {
    TodayRoute(:final controller) => TodayPage(
      sync: sync,
      controller: controller,
      onTask: _task,
      onTasks: (day) => _tasks(dueDay: day),
      onRooms: _rooms,
      onExams: _exams,
      onCourse: _course,
      onSchedule: (day) =>
          nav.open(ScheduleRoute(ScheduleController(day: day, weekView: true))),
    ),
    ScheduleRoute(:final controller) => SchedulePage(
      sync: sync,
      onRooms: _rooms,
      controller: controller,
      onAccount: widget.onAccount,
      onCourse: _course,
      onTask: _task,
    ),
    TasksRoute(:final controller) => TasksPage(
      sync: sync,
      controller: controller,
      onAccount: widget.onAccount,
    ),
    StudyRoute(:final controller) => StudyPage(
      sync: sync,
      controller: controller,
      onAccount: widget.onAccount,
      onTasks: (id) => _tasks(courseId: id),
    ),
    ServicesRoute(:final controller) => ServicesPage(
      key: ObjectKey(controller),
      data: sync,
      controller: controller,
    ),
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: nav,
    builder: (_, _) => ListenableBuilder(
      listenable: nav.current.controller,
      builder: (_, _) => _layout(nav.current),
    ),
  );

  Widget _layout(CampusRoute route) {
    final calendar = route.calendar;
    final bar = CampusBar(
      tab: route.section,
      onTab: _switch,
      onAccount: widget.onAccount,
    );
    return CallbackShortcuts(
      bindings: {
        for (final section in CampusSection.values)
          SingleActivator(section.shortcut, control: true): () =>
              _switch(section),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): _search,
        const SingleActivator(LogicalKeyboardKey.keyT, control: true): () =>
            _switch(CampusSection.today),
        const SingleActivator(LogicalKeyboardKey.keyL, control: true): () =>
            nav.open(StudyRoute(StudyController(courses: true))),
        const SingleActivator(LogicalKeyboardKey.keyE, control: true): _exams,
        const SingleActivator(LogicalKeyboardKey.escape): _back,
        const SingleActivator(LogicalKeyboardKey.f5): () {
          if (!sync.busy && sync.previewTime == null) sync.refresh();
        },
        if (calendar != null) ...{
          const SingleActivator(LogicalKeyboardKey.pageUp): () =>
              calendar.shift(sync, -7),
          const SingleActivator(LogicalKeyboardKey.pageDown): () =>
              calendar.shift(sync, 7),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              calendar.shift(sync, -1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              calendar.shift(sync, 1),
          const SingleActivator(LogicalKeyboardKey.home): () =>
              calendar.selectDay(sync, dayIndex(sync.now)),
        },
      },
      child: Focus(
        focusNode: _navigation,
        autofocus: true,
        child: PopScope(
          canPop: nav.atHome,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _back();
          },
          child: Scaffold(
            bottomNavigationBar: context.wide ? null : bar,
            body: SafeArea(
              bottom: context.wide,
              child: Row(
                children: [
                  if (context.wide) bar,
                  Expanded(
                    child: Column(
                      children: [
                        CampusHeader(
                          route: route,
                          sync: sync,
                          syncStatus: sync.statusText,
                          onSearch: _search,
                          onAccount: widget.onAccount,
                          onBack:
                              nav.linked ||
                                  (!context.wide &&
                                      route is ServicesRoute &&
                                      route.controller.selected != null)
                              ? _back
                              : null,
                        ),
                        if (sync.needsAttention && !sync.busy)
                          noticeLine(
                            context,
                            sync.statusText,
                            widget.onAccount,
                          ),
                        Expanded(
                          child: Swap(
                            id: route.section,
                            direction: nav.direction,
                            align: Alignment.topCenter,
                            child: SizedBox.expand(child: _page(route)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
