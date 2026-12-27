import 'package:cuc_page/app/campus_app.dart';
import 'package:cuc_page/app/sync/campus_sync.dart';
import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/courses/presentation/course_files.dart';
import 'package:cuc_page/features/search/application/campus_search.dart';
import 'package:cuc_page/features/tasks/application/task_controller.dart';
import 'package:cuc_page/features/today/application/day_agenda.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'navigation_test.dart' show showApp, press, tap;

void main() {
  test('today includes past and closed deadlines, but other open activities are not pending', () async {
    final data = CampusSync.preview(DateTime.utc(2026, 11, 18, 16), {
      CampusPart.courses: {
        'schema': 'cuc-courses/1',
        'courses': [
          {
            'id': 42,
            'name': '模拟课程',
            'homeworks': [
              {
                'id': 1,
                'title': '已关闭',
                'deadline': '2026-11-18T10:00',
                'is_closed': true,
              },
              {
                'id': 2,
                'title': '未列入待办',
                'deadline': '2026-11-19T13:00',
                'is_closed': false,
              },
              {
                'id': 3,
                'title': '当天稍晚',
                'deadline': '2026-11-18T21:00',
                'is_closed': false,
              },
              {
                'id': 4,
                'title': '待办',
                'deadline': '2026-11-20T13:00',
                'is_closed': false,
              },
            ],
          },
        ],
      },
      CampusPart.tasks: {
        'courseTasks': [
          for (final (id, title, until) in [
            (3, '当天稍晚', '2026-11-18T21:00'),
            (4, '待办', '2026-11-20T13:00'),
          ])
            {
              'id': id,
              'title': title,
              'course_id': 42,
              'end_time': until,
              'is_locked': false,
            },
        ],
      },
    });
    addTearDown(data.dispose);
    final list = TaskController(now: data.now);
    addTearDown(list.dispose);
    List<String> rows(TaskStatus status) {
      list.setStatus(status);
      return list
          .visible(data.work, data.handled, data.now)
          .map((w) => w.title)
          .toList();
    }

    expect(rows(TaskStatus.pending), ['当天稍晚', '待办']);
    expect(rows(TaskStatus.open), ['当天稍晚', '未列入待办', '待办']);
    expect(rows(TaskStatus.closed), ['已关闭']);
    expect(rows(TaskStatus.all), hasLength(4));
    final before = DayAgenda(data, data.today, processed: false);
    expect(before.nextDeadline?.title, '当天稍晚');
    expect(before.due.map((w) => w.title), ['当天稍晚', '已关闭']);
    await data.mark('homework/42/3');
    final agenda = DayAgenda(data, data.today, processed: false);
    expect(agenda.nextDeadline, isNull);
    expect(agenda.due.map((w) => w.title), ['已关闭', '当天稍晚']);
    expect(agenda.others.single.title, '待办');
    expect(
      DayAgenda(data, data.today + 1, processed: false).due.single.title,
      '未列入待办',
    );
    expect(rows(TaskStatus.pending), ['当天稍晚', '待办']);
  });

  testWidgets('a packed day offers the next deadline above a full timetable', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final prefs = AppPreferences();
    addTearDown(prefs.dispose);
    final data = CampusSync.preview(DateTime.utc(2026, 11, 18, 9), {
      CampusPart.timetable: {
        'week': 1,
        'calendar': {'XQKSRQ': '2026-11-16', 'ZZC': 1},
        'periods': [
          for (final (i, p) in cucPeriods.indexed)
            {'DM': i + 1, 'KSSJ': time(p.start), 'JSSJ': time(p.end)},
        ],
        'classes': [
          for (final start in [1, 3, 5, 7])
            {'KCM': '课程 $start', 'SKXQ': 3, 'KSJC': start, 'JSJC': start + 1},
        ],
      },
      CampusPart.tasks: {
        'courseTasks': [
          {
            'id': 11,
            'course_id': 42,
            'title': '实验报告及程序代码',
            'end_time': '2026-11-18T12:15:00+08:00',
            'is_locked': false,
          },
        ],
      },
    });
    addTearDown(data.dispose);
    await t.pumpWidget(CampusApp(model: prefs, sync: data));
    await t.pumpAndSettle();
    final shortcut = find.text('12:15 截止');
    expect(shortcut.hitTestable(), findsOneWidget);
    expect(
      t.getTopLeft(shortcut).dy,
      lessThan(t.getTopLeft(find.text('今日课表')).dy),
    );
    await press(t, shortcut);
    expect(find.text('作业详情'), findsOneWidget);
    await press(t, find.byTooltip('关闭'));
    await data.mark('homework/42/11');
    await t.pumpAndSettle();
    expect(shortcut, findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  test('only matching unobstructed attachments enter search, even in stale mixed snapshots', () {
    const until = '2026-11-22T13:00';
    final data = CampusSync.preview(DateTime.utc(2026, 11, 18), {
      CampusPart.courses: {
        'schema': 'cuc-courses/1',
        'courses': [
          {
            'id': 2,
            'name': '文档',
            'homeworks': [
              for (final i in [1, 2, 3, 4, 5, 6, 7])
                {
                  'id': i,
                  'title': '标题$i',
                  'deadline': until,
                  'restricted': i == 2,
                  'description': i == 1 ? '' : '要求$i',
                  'uploads': i == 7
                      ? null
                      : [
                          {
                            'id': i,
                            'name': '附件$i.zip',
                            'allow_download': false,
                          },
                        ],
                },
            ],
          },
        ],
      },
      CampusPart.tasks: {
        'courseTasks': [
          for (final i in [1, 2, 3, 4, 5, 6, 7])
            {
              'id': i,
              'title': i == 4 ? '重命名' : '标题$i',
              'course_id': 2,
              'end_time': i == 5 ? '2026-11-21T13:00' : until,
              if (i != 6) 'is_locked': i == 3,
            },
        ],
      },
    });
    addTearDown(data.dispose);
    final search = CampusSearch(data);
    expect(search.find('zip'), hasLength(1));
    expect(search.find('要求'), isEmpty);
    final item = (search.find('附件1.zip').single as TaskHit).task;
    expect(item.description, isEmpty);
    expect(fileInfo(item.files.single), '不可下载');
    for (final w in data.work.where((w) => w.activityId != '1')) {
      expect(w.files, isEmpty);
      if (w.activityId != '7') expect(w.description, isEmpty);
    }
    expect(
      data.work.singleWhere((w) => w.activityId == '7').filesUnavailable,
      isTrue,
    );
  });

  for (final (size, scale) in [
    (const Size(320, 640), 1.0),
    (const Size(390, 844), 2.0),
    (const Size(1360, 888), 1.0),
  ]) {
    testWidgets(
      'open a file from search, filter a course and inspect task attachments at $size x$scale',
      (t) async {
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await showApp(t, size);
        await press(t, find.byTooltip('搜索'));
        await tap(t, '资料');
        await t.enterText(find.byType(TextField), '路由 转发');
        await t.pumpAndSettle();
        await tap(t, '路由算法演示.pptx');
        expect(find.textContaining('不可下载'), findsOneWidget);
        expect(find.text('第三章 网络层'), findsOneWidget);
        expect(find.byType(ActivityLink), findsNothing);
        await press(t, find.byTooltip('关闭'));
        await tap(t, '计算机网络[04]');
        await tap(t, '查看课程');
        await tap(t, '课程资料');
        expect(find.text('第三章 网络层'), findsOneWidget);
        await t.enterText(find.byType(TextField), '传输 TCP');
        await t.pumpAndSettle();
        expect(find.text('路由算法演示.pptx'), findsNothing);
        await tap(t, 'TCP 报文结构.pdf');
        expect(find.text('可靠传输'), findsWidgets);
        for (int i = 0; i < 2; i++) {
          await press(t, find.byTooltip('关闭').last);
        }
        await press(t, find.byTooltip('搜索'));
        await t.enterText(find.byType(TextField), '分镜表模板');
        await t.pumpAndSettle();
        await tap(t, '分镜脚本');
        expect(find.text('分镜表模板.docx', findRichText: true), findsOneWidget);
        expect(find.text('41 KB'), findsOneWidget);
        expect(find.text('核对畅课记录'), findsNothing);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
}
