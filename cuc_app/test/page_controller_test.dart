import 'package:cuc_page/app/navigation/campus_navigation.dart';
import 'package:cuc_page/app/preview_data.dart';
import 'package:cuc_page/features/academic/application/study_controller.dart';
import 'package:cuc_page/features/schedule/application/schedule_controller.dart';
import 'package:cuc_page/features/tasks/application/task_controller.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'academic filters preserve expansion and reset only for a new snapshot',
    () {
      final one = previewSession(), two = previewSession();
      final study = StudyController();
      addTearDown(one.dispose);
      addTearDown(two.dispose);
      addTearDown(study.dispose);
      final tree = study.groupsFor(one.audit!);
      expect(tree.visible(), hasLength(4));
      tree.toggle(0);
      expect(tree.visible(), hasLength(6));
      tree.toggleSearch();
      tree.searchText = '实践';
      List<String> names() => [
        for (final (i, _) in tree.visible()) tree.data.nodes[i].name,
      ];
      expect(names(), ['实践与创新创业类', '创新创业实践', '专业实践']);
      tree.incomplete = true;
      expect(names(), ['实践与创新创业类', '创新创业实践']);
      tree.toggleSearch();
      tree.incomplete = false;
      study.setCourses(true);
      study.setCourses(false);
      expect(study.groupsFor(one.audit!).expanded(0), isTrue);
      expect(study.groupsFor(two.audit!).expanded(0), isFalse);
    },
  );
  test('destinations have distinct labels, shortcuts and matching roots', () {
    final all = CampusSection.values;
    expect(all.map((v) => v.label).toSet(), hasLength(all.length));
    expect(all.map((v) => v.shortcut).toSet(), hasLength(all.length));
    for (final section in all) {
      final route = section.root(DateTime.utc(2026));
      expect(route.section, section);
      route.controller.dispose();
    }
  });

  test('linked back restores course then week, tab selection starts over', () {
    final data = previewSession();
    final nav = CampusNavigation();
    addTearDown(nav.dispose);
    addTearDown(data.dispose);
    expect(nav.atHome, isTrue);
    nav.select(CampusSection.schedule, data.now);
    final calendar = (nav.current as ScheduleRoute).controller;
    var events = 0;
    calendar.addListener(() => events++);
    final next = data.weekAt(data.today + 7)!.items.first;
    calendar.selectLesson(data, next);
    expect(events, 1);
    expect(calendar.selected(data, data.weekAt(next.day)!), next);
    final study = StudyController(courseId: '1');
    nav.open(StudyRoute(study));
    final tasks = TaskController(now: data.now, courseId: '1');
    nav.open(TasksRoute(tasks));
    void back() => nav.back(wide: false, lessonPane: false);
    back();
    expect((nav.current as StudyRoute).controller.courseId, '1');
    back();
    expect(nav.current.controller, same(calendar));
    expect(calendar.activeDay(data), next.day);
    expect(nav.linked, isFalse);
    nav.open(TasksRoute(TaskController(now: data.now, courseId: '1')));
    nav.select(CampusSection.tasks, data.now);
    expect((nav.current as TasksRoute).controller.filtered, isFalse);
    expect(nav.linked, isFalse);
    back();
    expect(nav.atHome, isTrue);
  });

  test(
    'calendar ignores absent weeks and returning to today follows the clock',
    () {
      final data = previewSession();
      final state = ScheduleController();
      addTearDown(data.dispose);
      addTearDown(state.dispose);
      state.shift(data, -3000);
      expect(state.activeDay(data), data.today);
      state.shift(data, 7);
      expect(state.followsClock, isFalse);
      state.selectDay(data, data.today);
      expect(state.followsClock, isTrue);
      state.closeLesson();
      expect(state.selected(data, data.week!), isNull);
      state.selectDay(data, data.today);
      expect(state.selected(data, data.week!), isNotNull);
    },
  );

  test(
    'course, local mark, server status and type filters are independent',
    () {
      final data = previewSession();
      addTearDown(data.dispose);
      final state = TaskController(now: data.now, courseId: '1');
      addTearDown(state.dispose);
      List<Assignment> rows() =>
          state.visible(data.work, data.handled, data.now);
      expect(rows().single.title, '网络实验报告');
      state.setStatus(TaskStatus.closed);
      expect(rows().single.title, '网络层练习');
      state.apply(const TaskFilter(completion: Completion.handled));
      expect(rows(), isEmpty);
      state.clearFilters();
      expect(state.status, TaskStatus.closed);
      expect(state.filtered, isFalse);
      state.setStatus(TaskStatus.all);
      state.apply(const TaskFilter(type: TaskType.quiz));
      expect(rows().single.quiz, isTrue);
      state.apply(const TaskFilter(completion: Completion.handled));
      expect(rows().single.title, '进程调度实验');
      state.select(rows().single);
      state.closeDetail();
      expect(state.selected(rows()), isNull);
      expect(rows().single.title, '进程调度实验');
    },
  );
  test('reverse order keeps undated work after known dates', () {
    final data = previewSession();
    addTearDown(data.dispose);
    final state = TaskController(now: data.now);
    addTearDown(state.dispose);
    state.apply(const TaskFilter(reverseDue: true));
    const extra = Assignment(
      key: 'x',
      courseId: 'a',
      course: 'test',
      title: '待定',
      due: null,
      closed: null,
      locked: false,
    );
    final rows = state.visible([...data.work, extra], data.handled, data.now);
    expect(rows.last, extra);
    expect(rows.first.title, '进程调度实验');
    expect(groupByDeadline(rows, data.today).keys.last, '未设截止时间');
  });
}
