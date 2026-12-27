import 'dart:convert';
import 'dart:io';

import 'package:cuc_page/app/campus_app.dart';
import 'package:cuc_page/app/preview_data.dart';
import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:cuc_page/features/schedule/presentation/mobile_week.dart';
import 'package:cuc_page/features/tasks/application/task_controller.dart';
import 'package:cuc_page/features/tasks/presentation/tasks_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'navigation_test.dart' show tap, press;

void main() {
  test('view settings survive a cold restart without storing a course, query or task', () async {
    final folder = await Directory.systemTemp.createTemp('cuc-page-views-');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/preview-v2.json');
    await file.writeAsString(
      '{"dark":true,"future":82,"taskList":{"status":"retired","type":3,"completion":"invalid","reverseDue":"true"}}',
    );
    final settings = AppPreferences(file);
    addTearDown(settings.dispose);
    await settings.restore();
    final data = previewSession();
    addTearDown(data.dispose);
    final list = TaskController(now: data.now, preferences: settings);
    addTearDown(list.dispose);
    expect(list.status, TaskStatus.pending);
    expect(list.filter.active, isFalse);
    list.setStatus(TaskStatus.open);
    list.setCourse('sensitive-course-id');
    list.apply(
      const TaskFilter(
        type: TaskType.homework,
        completion: Completion.pending,
        reverseDue: true,
      ),
    );
    settings.setWeekView(true);
    list.setStatus(TaskStatus.closed);
    list.select(data.work.first);
    settings.setShowWeekend(true);
    settings.setIncompleteOnly(true);
    settings.setHomeProcessed(true);
    settings.setStudyProgress(true);
    await settings.flushed;
    expect(settings.saveError, isFalse);
    final raw = await file.readAsString();
    expect(raw, isNot(contains('sensitive-course-id')));
    expect(raw, isNot(contains(data.work.first.key)));
    expect(jsonDecode(raw)['future'], 82);

    final next = AppPreferences(file);
    addTearDown(next.dispose);
    await next.restore();
    final restored = TaskController(now: data.now, preferences: next);
    addTearDown(restored.dispose);
    expect(restored.status, TaskStatus.closed);
    expect(restored.filter.type, TaskType.homework);
    expect(restored.filter.completion, Completion.pending);
    expect(restored.filter.reverseDue, isTrue);
    expect(restored.courseId, isNull);
    expect(restored.pickedTask, isFalse);
    expect(
      next.dark && next.weekView && next.incompleteOnly && next.showWeekend,
      isTrue,
    );
    expect(next.reduced, isFalse);
    expect(next.homeProcessed, isTrue);
    expect(next.studyProgress, isTrue);
    restored.clearFilters();
    await next.flushed;
    await settings.restore();
    final cleared = TaskController(now: data.now, preferences: settings);
    addTearDown(cleared.dispose);
    expect(cleared.status, TaskStatus.closed);
    expect(cleared.filter.active, isFalse);
  });

  test('following links reveals the requested work and does not change saved filters', () {
    final data = previewSession();
    final prefs = AppPreferences()
      ..setTasks(
        const TaskListSettings(
          status: 'closed',
          type: 'quiz',
          completion: 'handled',
        ),
      );
    addTearDown(data.dispose);
    addTearDown(prefs.dispose);
    final w = data.work.firstWhere((w) => w.pending && !w.quiz);
    for (final controller in [
      TaskController(now: data.now, courseId: w.courseId, preferences: prefs),
      TaskController(now: data.now, task: w, preferences: prefs),
      TaskController(now: data.now, dueDay: w.day, preferences: prefs),
    ]) {
      addTearDown(controller.dispose);
      expect(
        controller.visible(data.work, data.handled, data.now),
        contains(w),
      );
      controller.setStatus(TaskStatus.all);
      controller.clearFilters();
      expect(prefs.tasks.status, 'closed');
      expect(prefs.tasks.type, 'quiz');
      expect(prefs.tasks.completion, 'handled');
    }
  });

  testWidgets(
    'phone remembers explicit calendar, task and audit filters across tabs and restarts',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final prefs = AppPreferences();
      addTearDown(prefs.dispose);
      Future<void> start() async {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(CampusApp(model: prefs));
        await t.pumpAndSettle();
      }

      await start();
      await tap(t, '作业');
      await tap(t, '已关闭');
      await press(t, find.byTooltip('作业筛选'));
      await press(t, find.text('作业').last);
      await tap(t, '未处理');
      await tap(t, '从晚到早');
      await tap(t, '应用筛选');
      expect(find.text('网络层练习'), findsOneWidget);
      await tap(t, '课表');
      await tap(t, '周课表');
      await tap(t, '五');
      expect(find.byType(MobileWeek), findsNothing);
      expect(prefs.weekView, isTrue);
      await tap(t, '学业');
      await tap(t, '学分进度');
      await tap(t, '仅未达标');
      expect(prefs.incompleteOnly, isTrue);
      await start();
      await tap(t, '课表');
      expect(find.byType(MobileWeek), findsOneWidget);
      await tap(t, '学业');
      expect(find.text('通识选修类'), findsNothing);
      await tap(t, '作业');
      final state = t.widget<TasksPage>(find.byType(TasksPage)).controller;
      expect(state.status, TaskStatus.closed);
      expect(state.filter.type, TaskType.homework);
      expect(state.filter.completion, Completion.pending);
      expect(state.filter.reverseDue, isTrue);
      expect(find.text('网络层练习'), findsOneWidget);
      await tap(t, '今天');
      expect(find.text('分镜脚本'), findsOneWidget);
      await tap(t, '当天作业');
      expect(find.text('分镜脚本'), findsOneWidget);
      expect(find.textContaining('11月18日截止'), findsOneWidget);
      expect(find.text('网络层练习'), findsNothing);
      expect(prefs.tasks.status, 'closed');
      await tap(t, '已关闭');
      expect(find.text('分镜脚本'), findsNothing);
      await press(t, find.byTooltip('返回上一级'));
      await tap(t, '作业');
      expect(find.text('网络层练习'), findsOneWidget);
      await tap(t, '清除筛选');
      await tap(t, '待办');
      expect(find.text('分镜脚本'), findsOneWidget);
      expect(prefs.tasks.status, 'pending');
      expect(prefs.tasks.completion, 'all');
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'desktop remembers the follow-up filter without hiding due work or changing task status',
    (t) async {
      final prefs = AppPreferences();
      addTearDown(prefs.dispose);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1360, 860);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(CampusApp(model: prefs));
      await t.pumpAndSettle();
      expect(find.text('网络实验报告'), findsOneWidget);
      await tap(t, '已处理');
      expect(prefs.homeProcessed, isTrue);
      expect(find.text('分镜脚本'), findsOneWidget);
      await tap(t, '作业');
      expect(find.text('网络实验报告'), findsOneWidget);
      await tap(t, '今天');
      expect(find.text('网络实验报告'), findsNothing);
      expect(find.text('分镜脚本'), findsOneWidget);
      await tap(t, '未处理');
      expect(prefs.homeProcessed, isFalse);
      expect(find.text('网络实验报告'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'desktop can always show weekends and revert to automatic display',
    (t) async {
      final prefs = AppPreferences();
      addTearDown(prefs.dispose);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1360, 860);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(CampusApp(model: prefs));
      await t.pumpAndSettle();
      await tap(t, '课表');
      await press(t, find.byTooltip('总是显示周末'));
      await tap(t, '作业');
      await tap(t, '课表');
      expect(find.text('周六'), findsOneWidget);
      await press(t, find.byTooltip('按排课自动显示周末'));
      expect(find.text('周六'), findsNothing);
      await press(t, find.byTooltip('下一周'));
      expect(find.text('周六'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
}
