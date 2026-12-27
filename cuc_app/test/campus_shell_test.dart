import 'package:cuc_page/app/navigation/campus_shell.dart';
import 'package:cuc_page/app/sync/campus_sync.dart';
import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/schedule/presentation/lesson_block.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _instant = DateTime.utc(2026, 11, 18, 7, 40);

Map<String, dynamic> _week({
  bool old = false,
  int last = 4,
  bool overlap = false,
}) {
  final today = _instant;
  final start = today.subtract(
    Duration(days: today.weekday - 1 + (old ? 7 : 0)),
  );
  final row = {
    'KCM': '图像构成',
    'SKXQ': today.weekday,
    'KSJC': 1,
    'JSJC': last,
    'JASMC': '创作教室',
    'SKJS': '教师甲',
  };
  return {
    'week': 1,
    'calendar': {'ZZC': 19, 'XQKSRQ': start.toIso8601String().split('T').first},
    'periods': [
      for (final (i, p) in cucPeriods.indexed)
        {'DM': i + 1, 'KSSJ': time(p.start), 'JSSJ': time(p.end)},
    ],
    'classes': [
      row,
      if (overlap) {...row, 'KCM': '重叠课程'},
    ],
  };
}

CampusSync _data() => CampusSync.preview(_instant, {
  CampusPart.timetable: _week(),
  CampusPart.tasks: {
    'courseTasks': [
      {
        'title': '未开放作业',
        'type': 'homework',
        'is_locked': true,
        'course_id': 11,
        'id': 34,
        'end_time': '2099-01-03T20:00:00Z',
      },
      {
        'title': '已开放作业',
        'type': 'homework',
        'is_locked': false,
        'course_id': 11,
        'id': 35,
        'end_time': '2099-01-01T22:30:00Z',
      },
    ],
  },
  CampusPart.courses: {
    'schema': 'cuc-courses/1',
    'courses': [
      {
        'id': '11',
        'name': '空间艺术',
        'homeworks': [
          {
            'id': '34',
            'title': '未开放作业',
            'deadline': '2099-01-04T04:00',
            'description': '受限内容不可显示',
          },
          {
            'id': '35',
            'title': '已开放作业',
            'deadline': '2099-01-02T06:30',
            'description': '完成模型并记录思路',
          },
        ],
      },
    ],
  },
  CampusPart.exams: {
    'exams': [
      {'KCM': '视听考试', 'KSRQ': '2099-03-16', 'KSSJMS': '上午第三场', 'ZWH': '28'},
    ],
    'pendingExams': [
      {'KCM': '待排笔试'},
    ],
  },
  CampusPart.audit: {
    'schema': 'cuc-audit/1',
    'plan': '艺术培养方案',
    'year': '2026',
    'groups': [
      {'KZM': '数学基础', 'childIndexes': []},
    ],
    'roots': [0],
  },
});

Future<void> _show(
  WidgetTester t,
  Size size,
  CampusSync sync, {
  VoidCallback? onAccount,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(sync.dispose);
  await t.pumpWidget(
    Store(
      model: AppPreferences(),
      child: MaterialApp(
        theme: design(false),
        home: CampusShell(sync: sync, onAccount: onAccount ?? () {}),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, String label) async {
  final item = find.text(label).first;
  await t.ensureVisible(item);
  await t.pumpAndSettle();
  await t.tap(item);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _close(WidgetTester t) async {
  await t.tap(find.byTooltip('关闭'));
  await t.pumpAndSettle();
}

void main() {
  for (final size in [const Size(1024, 824), const Size(1440, 900)]) {
    testWidgets(
      'Saturday classes span the right slots and receive taps at $size',
      (t) async {
        final raw = _week();
        raw['classes'] = [
          for (final (day, first, last) in [
            (6, 1, 4),
            (6, 5, 8),
            (6, 9, 12),
            (7, 1, 2),
            (7, 3, 4),
          ])
            {
              'KCM': '合成$day-$first',
              'SKXQ': day,
              'KSJC': first,
              'JSJC': last,
              'JASMC': '示例教室 $first',
            },
        ];
        final sync = CampusSync.preview(_instant, {CampusPart.timetable: raw});
        await _show(t, size, sync);
        await _tap(t, '课表');
        expect(find.byType(LessonBlock), findsNWidgets(5));
        Rect card(String name) => t.getRect(
          find.ancestor(
            of: find.text(name),
            matching: find.byType(LessonBlock),
          ),
        );
        final a = card('合成6-1'), b = card('合成6-5'), c = card('合成6-9');
        expect(a.top, closeTo(card('合成7-1').top, .1));
        expect(a.bottom, closeTo(card('合成7-3').bottom, .1));
        expect(b.height, closeTo(a.height, .1));
        expect(c.height, closeTo(b.height, .1));
        expect(c.top, greaterThan(b.bottom));
        expect(a.center.dx, closeTo(t.getCenter(find.text('周六').first).dx, .1));
        await t.tapAt(a.bottomCenter - const Offset(0, 12));
        await t.pumpAndSettle();
        expect(find.text('课程详情'), findsOneWidget);
        expect(find.textContaining('08:00 – 12:00'), findsWidgets);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  for (final size in [const Size(320, 640), const Size(1260, 820)]) {
    testWidgets(
      'Synced data across four sections and course details at $size',
      (t) async {
        final sync = _data();
        var clicked = 0;
        await _show(t, size, sync, onAccount: () => clicked++);
        expect(find.text('图像构成'), findsOneWidget);
        await t.tap(find.byTooltip('账号与同步'));
        expect(clicked, 1);
        final mobile = size.width < 850;
        await _tap(t, '课表');
        expect(find.text('第1周'), findsWidgets);
        await _tap(t, '图像构成');
        expect(find.text('课程详情'), findsOneWidget);
        expect(find.text('教师甲'), findsWidgets);
        expect(find.textContaining('08:00 – 12:00'), findsWidgets);
        if (mobile) await _close(t);
        await _tap(t, '考试');
        expect(find.text('待排笔试'), findsOneWidget);
        await _tap(t, '视听考试');
        expect(find.text('座位号  28'), findsOneWidget);
        expect(find.textContaining('上午第三场'), findsWidgets);
        await _close(t);
        await _tap(t, '学业');
        await _tap(t, '我的课程');
        if (mobile) await _tap(t, '空间艺术');
        expect(find.text('考勤'), findsOneWidget);
        expect(find.text('示例数据'), findsNothing);
        await _tap(t, '作业');
        expect(find.textContaining('06:30'), findsWidgets);
        expect(
          t.getTopLeft(find.text('已开放作业').first).dy,
          lessThan(t.getTopLeft(find.text('未开放作业').first).dy),
        );
        await _tap(t, '未开放作业');
        expect(find.text('受限内容不可显示'), findsNothing);
        expect(find.textContaining('任务受限'), findsOneWidget);
        if (mobile) await _close(t);
        await _tap(t, '已开放作业');
        expect(find.textContaining('06:30 截止'), findsOneWidget);
        expect(find.text('完成模型并记录思路'), findsOneWidget);
        if (mobile) await _close(t);
        await _tap(t, '学业');
        await _tap(t, '学分进度');
        expect(find.text('艺术培养方案'), findsOneWidget);
        expect(find.text('只读文件'), findsNothing);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.text('图像构成'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('No connection never shows fake records or false zero counts', (
    t,
  ) async {
    final sync = CampusSync.preview(
      _instant,
      {
        CampusPart.exams: {'exams': [], 'pendingExams': null},
      },
      issues: {CampusPart.timetable: SyncIssue.login},
    );
    await _show(t, const Size(360, 750), sync);
    expect(find.text('部分登录已过期'), findsOneWidget);
    expect(find.text('今天的课表尚未同步'), findsOneWidget);
    await _tap(t, '课表');
    await _tap(t, '考试');
    expect(find.text('待排信息暂不可用'), findsOneWidget);
    expect(find.text('暂无待排考试'), findsNothing);
    for (final tab in ['作业', '课程', '学分进度']) {
      await _tap(t, tab == '课程' ? '学业' : tab);
      expect(find.text('$tab尚未同步'), findsOneWidget);
      expect(find.text('查看同步状态'), findsOneWidget);
    }
    await t.pumpWidget(const SizedBox());
  });

  for (final overlap in [false, true]) {
    testWidgets('Old and unusual schedules stay readable, overlap $overlap', (
      t,
    ) async {
      final sync = CampusSync.preview(_instant, {
        CampusPart.timetable: _week(
          old: true,
          last: overlap ? 4 : 3,
          overlap: overlap,
        ),
      });
      await _show(t, const Size(370, 800), sync);
      expect(find.text('图像构成'), findsNothing);
      expect(find.textContaining('本周课表尚未更新'), findsOneWidget);
      await _tap(t, '课表');
      expect(find.textContaining('缓存'), findsOneWidget);
      expect(find.text('图像构成'), findsOneWidget);
      if (overlap) expect(find.text('重叠课程'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }
}
