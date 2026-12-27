import 'package:cuc_page/app/campus_app.dart';
import 'package:cuc_page/app/preview_data.dart';
import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/schedule/application/week_summary.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/week_slots.dart';
import 'package:cuc_page/features/schedule/presentation/calendar_pager.dart';
import 'package:cuc_page/features/schedule/presentation/mobile_week.dart';
import 'package:cuc_page/features/schedule/presentation/week_picker.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'navigation_test.dart' show showApp, press, tap;

void main() {
  testWidgets(
    'short, vertical and diagonal flicks stay on today including a short list',
    (t) async {
      await showApp(t, const Size(393, 852));
      final page = find.byType(CalendarPager);
      for (final move in const [
        Offset(-31, 0),
        Offset(-84, -260),
        Offset(210, -260),
        Offset(108, 210),
        Offset(110, 90),
      ]) {
        await t.fling(page, move, 1500);
        await t.pumpAndSettle();
        expect(find.text('今日课表'), findsOneWidget, reason: '$move');
        expect(find.text('11月18日'), findsOneWidget);
      }
      await tap(t, '六');
      expect(find.text('当天没有排课'), findsOneWidget);
      await t.fling(page, const Offset(-95, 180), 1500);
      await t.pumpAndSettle();
      expect(find.text('11月21日'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'drag translates content, returns short drags and ignores cancellation',
    (t) async {
      await showApp(t, const Size(393, 852));
      final title = find.text('今日课表');
      final before = t.getTopLeft(title);
      final header = t.getCenter(find.text('三'));
      final finger = await t.startGesture(before + const Offset(170, 8));
      await finger.moveBy(const Offset(-35, 3));
      await t.pump();
      expect(t.getTopLeft(title).dx, closeTo(before.dx - 35, 1));
      expect(t.getCenter(find.text('三')), header);
      await t.pump(const Duration(milliseconds: 300));
      await finger.up();
      await t.pumpAndSettle();
      expect(t.getTopLeft(title), before);
      final next = await t.startGesture(before + const Offset(230, 12));
      await next.moveBy(const Offset(-155, 0));
      await t.pump();
      await next.cancel();
      await t.pumpAndSettle();
      expect(t.getTopLeft(title), before);
    },
  );

  testWidgets(
    'home swipes one day at a time across Sunday, taps and back reset the date',
    (t) async {
      await showApp(t, const Size(393, 852));
      final page = find.byType(CalendarPager);
      await t.fling(page, const Offset(-285, 2), 1950);
      await t.pumpAndSettle();
      expect(find.text('11月19日'), findsOneWidget);
      expect(find.text('操作系统[01]'), findsOneWidget);
      await t.drag(page, const Offset(135, 9));
      await t.pumpAndSettle();
      expect(find.text('今日课表'), findsOneWidget);
      await tap(t, '日');
      await t.fling(page, const Offset(-183, 3), 850);
      await t.pumpAndSettle();
      expect(find.text('11月23日'), findsOneWidget);
      expect(find.text('第12周'), findsOneWidget);
      await tap(t, '回到今天');
      expect(find.text('今日课表'), findsOneWidget);
      expect(find.text('今日截止'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'vertical scroll really moves the long page without selecting a day',
    (t) async {
      await showApp(t, const Size(320, 480));
      final list = t.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(CalendarPager),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(list.position.pixels, 0);
      await t.drag(find.byType(CalendarPager), const Offset(65, -145));
      await t.pumpAndSettle();
      expect(list.position.pixels, greaterThan(50));
      expect(find.text('11月18日'), findsOneWidget);
    },
  );

  testWidgets(
    'trackpad pans are axis locked and pinch gestures never change dates',
    (t) async {
      await showApp(t, const Size(1280, 800));
      const position = Offset(435, 389);
      final trackpad = await t.createGesture(kind: PointerDeviceKind.trackpad);
      for (final (pan, scale) in [
        (const Offset(151, -270), 1.0),
        (const Offset(-170, 5), 1.2),
        (const Offset(-170, 7), 1.0),
      ]) {
        await trackpad.panZoomStart(position);
        await trackpad.panZoomUpdate(position, pan: pan, scale: scale);
        await t.pump(const Duration(milliseconds: 90));
        await trackpad.panZoomEnd();
        await t.pumpAndSettle();
        expect(
          find.text(scale != 1 || pan.dy < 0 ? '11月18日' : '11月19日'),
          findsOneWidget,
        );
      }
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'another gesture during settling advances just one day, even on the strip',
    (t) async {
      await showApp(t, const Size(393, 852));
      for (final d in [19, 20, 21]) {
        final drag = await t.startGesture(t.getCenter(find.text('六')));
        await drag.moveBy(const Offset(-170, 0));
        await t.pump();
        await drag.up();
        await t.pump();
        await t.pump(const Duration(milliseconds: 48));
        expect(find.text('11月$d日'), findsOneWidget);
      }
      await t.pumpAndSettle();
      expect(find.text('当天没有排课'), findsOneWidget);
      expect(find.text('第11周'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('weekly dates remain aligned with late periods when scrolling', (
    t,
  ) async {
    await showApp(t, const Size(360, 650));
    await tap(t, '周课表');
    final before = t.getCenter(find.text('五'));
    await t.drag(find.byType(MobileWeek), const Offset(14, -280));
    await t.pumpAndSettle();
    expect(t.getCenter(find.text('五')), before);
    expect(find.text('本周待办'), findsOneWidget);
    expect(find.text('第11周'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a slow drag commits without any animation in reduced motion', (
    t,
  ) async {
    final prefs = AppPreferences()..setReduced(true);
    addTearDown(prefs.dispose);
    await t.pumpWidget(CampusApp(model: prefs));
    await t.pumpAndSettle();
    final finger = await t.startGesture(const Offset(600, 280));
    await finger.moveBy(const Offset(-210, 5));
    await t.pump(const Duration(milliseconds: 800));
    expect(find.text('操作系统[01]'), findsNothing);
    await finger.up();
    await t.pump();
    expect(find.text('11月19日'), findsOneWidget);
    expect(find.text('今日课表'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'semester boundaries resist a swipe without jumping into a missing week',
    (t) async {
      await showApp(t, const Size(390, 830));
      await press(t, find.byTooltip('切换教学周'));
      await tap(t, '第 1 周');
      await tap(t, '一');
      await t.fling(find.byType(CalendarPager), const Offset(210, 0), 1300);
      await t.pumpAndSettle();
      expect(find.text('9月7日'), findsOneWidget);
      expect(find.text('第1周'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  for (final (size, scale) in [
    (const Size(320, 640), 1.0),
    (const Size(390, 844), 2.0),
    (const Size(430, 900), 1.0),
    (const Size(732, 400), 1.0),
  ]) {
    testWidgets(
      'mobile week shows all seven dates, opens blocks and drills into a day at $size x$scale',
      (t) async {
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await showApp(t, size);
        await tap(t, '周课表');
        final grid = find.byType(MobileWeek);
        expect(grid, findsOneWidget);
        Finder within(String value) =>
            find.descendant(of: grid, matching: find.text(value));
        for (final d in '一二三四五六日'.split('')) {
          expect(within(d), findsOneWidget);
          expect(t.getCenter(within(d)).dx, inInclusiveRange(0.0, size.width));
        }
        await press(t, within('计算机网络').first);
        expect(find.text('课程详情'), findsOneWidget);
        await press(t, find.byTooltip('关闭'));
        await press(t, find.byTooltip('下一周'));
        expect(within('数字图像处理'), findsOneWidget);
        await press(t, within('六'));
        expect(find.byType(WeekStrip), findsOneWidget);
        expect(find.text('数字图像处理[02]'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  test(
    'weekly marks use the same local pending state as the home list',
    () async {
      final demo = previewSession();
      addTearDown(demo.dispose);
      expect(WeekSummary(demo, demo.week!).counts(demo.today), (2, 1, 0));
      await demo.mark('homework/4/1');
      expect(WeekSummary(demo, demo.week!).counts(demo.today), (2, 0, 0));
      expect(
        WeekSummary(
          demo,
          demo.weekAt(demo.today + 7)!,
        ).counts(demo.today + 6).$3,
        1,
      );
    },
  );

  test(
    'single periods, nested and consecutive collisions retain every lesson',
    () {
      final w = AccountWeek.parse({
        'week': 1,
        'calendar': {'XQKSRQ': '2026-11-16', 'ZZC': 1},
        'periods': [
          for (final (i, p) in cucPeriods.indexed)
            {'DM': i + 1, 'KSSJ': time(p.start), 'JSSJ': time(p.end)},
        ],
        'classes': [
          for (final (a, b) in [(1, 4), (2, 2), (4, 6), (7, 7), (9, 12)])
            {'KCM': '课$a', 'SKXQ': 7, 'KSJC': a, 'JSJC': b, 'JASMC': '楼'},
        ],
      });
      final slots = WeekSlot.group(w);
      expect(
        [for (final s in slots) (s.first, s.last, s.count)],
        [(1, 6, 3), (7, 7, 1), (9, 12, 1)],
      );
    },
  );
}
