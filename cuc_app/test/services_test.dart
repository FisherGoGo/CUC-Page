import 'package:cuc_page/app/preview_data.dart';
import 'package:cuc_page/core/platform/campus_bridge.dart';
import 'package:cuc_page/features/search/application/campus_search.dart';
import 'package:cuc_page/features/services/application/service_directory.dart';
import 'package:cuc_page/features/services/application/services_controller.dart';
import 'package:cuc_page/features/services/domain/campus_card.dart';
import 'package:cuc_page/features/services/domain/classrooms.dart';
import 'package:cuc_page/features/services/domain/labs.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'navigation_test.dart' show press, showApp, tap;

void main() {
  test('every service has a single directory entry and searchable aliases', () {
    final session = previewSession();
    addTearDown(session.dispose);
    final search = CampusSearch(session);
    expect(
      serviceDirectory.map((e) => e.service),
      unorderedEquals(SchoolService.values),
    );
    expect(
      serviceDirectory.where((e) => e.external).map((e) => e.service),
      unorderedEquals([SchoolService.grades, SchoolService.venues]),
    );
    for (final (word, service) in [
      ('饭卡', SchoolService.card),
      ('绩点', SchoolService.grades),
      ('自习室', SchoolService.rooms),
      ('录音棚', SchoolService.labs),
      ('转播车', SchoolService.venues),
    ]) {
      final hit =
          search.find(word, category: SearchCategory.services).single
              as ServiceHit;
      expect(hit.entry.service, service);
    }
    final result = search.overview('计网');
    final all = search.find('计网', category: SearchCategory.lessons);
    expect(result.hits.first, isA<CourseHit>());
    expect(result.hits.whereType<LessonHit>().single, same(all.first));
    expect(result.hiddenLessons, all.length - 1);
    expect(result.hiddenLessons, greaterThan(0));
    expect(search.overview('计网 301').hiddenLessons, 0);
    expect(search.overview('计网', category: SearchCategory.lessons).hits, all);
  });

  test('availability requires all requested periods in the same room and on the same day', () {
    final session = previewSession();
    addTearDown(session.dispose);
    final day = session.today;
    const a = (start: 480, end: 530), b = (start: 540, end: 590);
    final row = {
      'date': roomDate(day),
      'groups': [
        {
          'group': '立德楼 1–3 层',
          'times': [
            [a.start, a.end],
            [b.start, b.end],
          ],
          'rooms': [
            {
              'name': '101',
              'seats': 100,
              'available': [0],
            },
            {
              'name': '102',
              'seats': 100,
              'available': [1],
            },
            {
              'name': '103',
              'seats': null,
              'available': [0, 1],
            },
            {
              'name': '104',
              'seats': 80,
              'available': [0, 1],
            },
            {'name': '105', 'seats': 100, 'available': <int>[]},
          ],
        },
      ],
    };
    final data = ClassroomDay.parse(row, day);
    expect(data.buildings, ['立德楼']);
    expect(data.matches(), hasLength(4));
    expect(data.matches(periods: {a, b}), hasLength(2));
    expect(data.matches(periods: {a, b}, minimum: 80).single.name, '104');
    expect(data.matches(periods: {a, b}, minimum: 81), isEmpty);
    expect(data.matches(periods: {a, b}, after: a.end), isEmpty);
    expect(data.matches(building: '博学楼'), isEmpty);
    expect(() => ClassroomDay.parse(row, day + 1), throwsFormatException);
    final filters = RoomSelection(startDay: day, gap: (start: 477, end: 563));
    expect(filters.periodsFor(data.slots, 0), {a});
    filters.day = day + 1;
    expect(filters.periodsFor(data.slots, 0), isEmpty);
    filters.apply(80, {b});
    filters.day = day;
    expect(filters.periodsFor(data.slots, 0), {b});
    expect(filters.suggested, isNull);
    filters.reset();
    expect(filters.periodsFor(data.slots, 0), isEmpty);
  });

  test('lab pagination checks IDs, prefix continuity and the daily flag', () {
    const lab = {'id': '12', 'name': '机房', 'daily': '当日未开放'};
    const row = {
      'labs': [lab],
      'more': true,
    };
    final first = LabDirectory.parse(row);
    expect(first.items.single.available, isFalse);
    expect(
      () => LabDirectory.parse(row, previous: first),
      throwsFormatException,
    );
    for (final id in ['12', '123&other=8', '']) {
      expect(
        () => LabDirectory.parse({
          'labs': [
            lab,
            {...lab, 'id': id},
          ],
          'more': false,
        }),
        throwsFormatException,
      );
    }
    expect(
      () => LabDirectory.parse({
        'labs': [
          {...lab, 'id': '34'},
        ],
        'more': false,
      }, previous: first),
      throwsFormatException,
    );
    expect(
      () => ServiceQuery.labs('机房', 0).options['part'] = 'grades',
      throwsUnsupportedError,
    );
  });

  test('card stores integer cents in memory, rejects incomplete records and other dates', () {
    expect(yuan(-1), '−¥0.01');
    expect(yuan(0), '¥0.00');
    expect(yuan(123456), '¥1234.56');
    expect(() => CardBalance.parse({'cents': 2.5}), throwsFormatException);
    const item = {
      'merchant': '校园餐厅',
      'event': '消费',
      'cents': -20,
      'time': '2026-11-18 00:01:00',
    };
    const page = {
      'start': '2026-11-11',
      'end': '2026-11-18',
      'total': 4,
      'items': [item],
    };
    expect(CardTransactions.parse(page).items.single.cents, -20);
    expect(CardTransactions.parse(page).totals, isNull);
    expect(CardTransactions.parse({...page, 'total': 1}).totals, (
      incoming: 0,
      outgoing: 20,
    ));
    expect(
      () => CardTransactions.parse(page, period: CardPeriod.today),
      throwsFormatException,
    );
    for (final partial in [
      {'end': '2026-11-17'},
      {'total': 0},
      {'items': <Json>[]},
      {
        'items': [
          {...item, 'cents': 'not cents'},
        ],
      },
    ]) {
      expect(
        () => CardTransactions.parse({...page, ...partial}),
        throwsFormatException,
      );
    }
  });

  testWidgets(
    'a free period preselects only whole slots and back goes straight to the agenda',
    (t) async {
      await showApp(t, const Size(393, 852));
      await tap(t, '查教室');
      expect(find.textContaining('课间空档'), findsOneWidget);
      expect(find.text('2 个时段'), findsOneWidget);
      await press(t, find.byTooltip('后一天'));
      expect(find.textContaining('课间空档'), findsNothing);
      await press(t, find.byTooltip('前一天'));
      expect(find.text('2 个时段'), findsOneWidget);
      await press(t, find.byTooltip('返回上一级'));
      expect(find.text('查教室'), findsOneWidget);
      await tap(t, '课表');
      await tap(t, '查教室');
      expect(find.text('2 个时段'), findsOneWidget);
      await press(t, find.byTooltip('返回上一级'));
      expect(find.text('日课表'), findsOneWidget);
    },
  );

  testWidgets(
    'service search links back and an external entry in demo never navigates',
    (t) async {
      await showApp(t, const Size(393, 852));
      await press(t, find.byTooltip('搜索'));
      await t.enterText(find.byType(TextField), '饭卡');
      await t.pumpAndSettle();
      await tap(t, '校园卡');
      expect(find.byTooltip('显示余额'), findsOneWidget);
      await press(t, find.byTooltip('返回上一级'));
      expect(find.text('今日课表'), findsOneWidget);
      await tap(t, '校园');
      await tap(t, '成绩查询');
      expect(find.textContaining('当前为示例模式'), findsOneWidget);
    },
  );

  testWidgets(
    'notices, attachments and study progress stay inside the academic section',
    (t) async {
      await showApp(t, const Size(393, 852));
      await tap(t, '学业');
      expect(
        t.getTopLeft(find.text('操作系统[01]')).dy,
        lessThan(t.getTopLeft(find.text('数字图像处理[02]')).dy),
      );
      await tap(t, '公告');
      expect(find.text('本周上课地点调整'), findsOneWidget);
      await tap(t, '平台公告');
      await tap(t, '教学平台维护通知');
      expect(find.text('维护安排.pdf'), findsOneWidget);
      await press(t, find.byTooltip('关闭').last);
      await tap(t, '我的课程');
      await tap(t, '计算机网络[04]');
      await tap(t, '学习进度');
      expect(find.text('畅课学习进度'), findsOneWidget);
      expect(find.text('已完成 3 项'), findsOneWidget);
      await press(t, find.byTooltip('关闭').last);
      expect(find.text('课程资料'), findsOneWidget);
    },
  );

  for (final size in [
    const Size(320, 640),
    const Size(393, 852),
    const Size(850, 670),
    const Size(1330, 887),
  ]) {
    testWidgets(
      'building, multi-period and seat filters survive refresh and date changes $size',
      (t) async {
        await showApp(t, size, dark: size.width == 393);
        await tap(t, '校园');
        await tap(t, '空闲教室');
        await tap(t, '立德楼');
        expect(find.text('6 间教室可约'), findsOneWidget);
        await tap(t, '时段与容量');
        await tap(t, '50');
        for (final label in ['13:30–14:20', '14:20–15:10']) {
          await press(t, find.widgetWithText(FilterChip, label));
        }
        await tap(t, '应用筛选');
        expect(find.textContaining('2 个时段'), findsOneWidget);
        expect(find.textContaining('至少 50 座'), findsOneWidget);
        expect(find.text('2 间教室可约'), findsOneWidget);
        await press(t, find.byTooltip('刷新教室'));
        expect(find.text('2 间教室可约'), findsOneWidget);
        await press(t, find.byTooltip('后一天'));
        expect(find.textContaining('至少 50 座'), findsOneWidget);
        await press(t, find.byTooltip('选择查询日期'));
        await press(t, find.byTooltip('下个月'));
        expect(find.text('2026 年 12 月'), findsOneWidget);
        await press(t, find.text('回到今天').last);
        expect(find.text('2 间教室可约'), findsOneWidget);
        await tap(t, '重置');
        expect(find.text('12 间教室可约'), findsOneWidget);
      },
    );

    testWidgets(
      'lab availability and name search work on a second-level page $size',
      (t) async {
        await showApp(t, size, dark: size.width == 850);
        await tap(t, '校园');
        await tap(t, '实验室开放预约');
        await tap(t, '当日可约 2');
        expect(find.text('语言录音室'), findsNothing);
        await tap(t, '加载更多实验室');
        expect(find.text('已加载 7'), findsOneWidget);
        expect(find.text('当日可约 3'), findsOneWidget);
        await t.enterText(find.byType(TextField), '录音');
        await tap(t, '查询');
        expect(find.text('语言录音室'), findsOneWidget);
        expect(find.text('当日可约 0'), findsOneWidget);
        await press(t, find.byTooltip('清空搜索'));
        expect(find.text('已加载 5'), findsOneWidget);
        if (size.width < 850) {
          await press(t, find.byTooltip('返回上一级'));
          expect(find.text('空闲教室'), findsOneWidget);
          expect(find.text('语言录音室'), findsNothing);
        }
      },
    );

    testWidgets(
      'masked card, explicit transactions and privacy on resume $size',
      (t) async {
        await showApp(t, size, dark: size.width == 320);
        await tap(t, '校园');
        await tap(t, '校园卡');
        expect(find.text('¥83.60'), findsNothing);
        expect(find.text('校园餐厅'), findsNothing);
        await press(t, find.byTooltip('显示余额'));
        expect(find.text('¥83.60'), findsOneWidget);
        await tap(t, '查询近期流水');
        expect(find.text('校园餐厅'), findsOneWidget);
        expect(find.text('−¥4.50'), findsOneWidget);
        expect(find.text('支出  ¥8.30'), findsOneWidget);
        expect(find.text('入账  ¥50.00'), findsOneWidget);
        await press(
          t,
          find.descendant(of: find.byType(Choose), matching: find.text('今天')),
        );
        expect(find.text('支出  ¥4.50'), findsOneWidget);
        expect(find.text('校园超市'), findsNothing);
        await tap(t, '近 30 天');
        expect(find.text('支出  ¥8.30'), findsOneWidget);
        expect(find.text('校园超市'), findsOneWidget);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pumpAndSettle();
        expect(find.text('¥83.60'), findsNothing);
        expect(find.text('校园餐厅'), findsNothing);
        expect(find.byTooltip('显示余额'), findsOneWidget);
        expect(find.text('查询近期流水'), findsOneWidget);
      },
    );
  }
}
