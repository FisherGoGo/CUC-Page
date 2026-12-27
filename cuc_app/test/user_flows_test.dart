import 'package:cuc_page/app/campus_app.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'navigation_test.dart' show showApp, press, tap;

Future<void> search(WidgetTester t, String query) async {
  await press(t, find.byTooltip('搜索'));
  await t.enterText(find.byType(TextField), query);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void main() {
  testWidgets('standalone demo uses only ephemeral data and preferences', (
    t,
  ) async {
    final app = CampusApp.demo();
    expect(app.sync, isNull);
    expect(app.model.file, isNull);
    await t.pumpWidget(app);
    await t.pumpAndSettle();
    expect(find.textContaining('示例数据，关闭后重置'), findsOneWidget);
    expect(find.text('计算机网络[04]'), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
    'the center of the phone course action row is tappable and Back restores the course',
    (t) async {
      const size = Size(412, 876);
      await showApp(t, size);
      await tap(t, '作业');
      await search(t, '2111030295');
      await press(t, find.text('操作系统[01]').first);
      final button = find.text('本课作业与测验');
      await t.ensureVisible(button);
      await t.pumpAndSettle();
      await t.tapAt(Offset(size.width / 2, t.getCenter(button).dy));
      await t.pumpAndSettle();
      expect(find.text('进程调度实验'), findsOneWidget);
      expect(find.text('清除筛选'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(button, findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'academic groups and the search input survive a round trip to courses',
    (t) async {
      await showApp(t, const Size(1280, 900));
      await tap(t, '学业');
      await tap(t, '学分进度');
      await tap(t, '专业教育类');
      await press(t, find.byTooltip('搜索课程组'));
      await t.enterText(find.byType(TextField), '专业核心');
      await t.pumpAndSettle();
      await tap(t, '我的课程');
      await tap(t, '学分进度');
      expect(find.text('专业核心'), findsOneWidget);
      await press(t, find.byTooltip('关闭检索'));
      expect(find.text('专业核心课程组'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
  for (final size in [const Size(320, 640), const Size(1330, 887)]) {
    final wide = size.width > 850;
    testWidgets('lesson to course to tasks and back preserves week at $size', (
      t,
    ) async {
      await showApp(t, size);
      await tap(t, '课表');
      await press(t, find.byTooltip('下一周'));
      expect(find.text('第12周'), findsOneWidget);
      await tap(t, '计算机网络[04]');
      await tap(t, '查看课程');
      await tap(t, '本课作业与测验');
      expect(find.text('网络实验报告'), findsWidgets);
      expect(find.text('分镜脚本'), findsNothing);
      await press(t, find.byTooltip('返回上一级'));
      expect(find.text('本课作业与测验'), findsOneWidget);
      if (wide) {
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
      } else {
        await t.binding.handlePopRoute();
      }
      await t.pumpAndSettle();
      expect(find.text('第12周'), findsOneWidget);
      expect(find.text('计算机网络[04]'), findsWidgets);
      expect(find.byTooltip('返回上一级'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
    testWidgets(
      'empty result with active filters recovers in one tap at $size',
      (t) async {
        await showApp(t, size);
        await tap(t, '作业');
        await tap(t, '全部课程');
        await press(t, find.widgetWithText(ListTile, '计算机网络[04]'));
        expect(find.text('分镜脚本'), findsNothing);
        await press(t, find.byTooltip('作业筛选'));
        await press(t, find.text('测验').last);
        await tap(t, '应用筛选');
        expect(find.text('没有符合条件的任务'), findsOneWidget);
        await tap(t, '清除筛选');
        expect(find.text('全部课程'), findsOneWidget);
        expect(find.text('分镜脚本'), findsWidgets);
        expect(find.text('清除筛选'), findsNothing);
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets(
      'search clear and submit go directly to the matched exam at $size',
      (t) async {
        await showApp(t, size);
        await search(t, '不存在的课程');
        expect(find.text('没有匹配的结果'), findsOneWidget);
        await press(t, find.byTooltip('清空搜索'));
        await t.enterText(find.byType(TextField), '考试 203');
        await t.pumpAndSettle();
        await t.testTextInput.receiveAction(TextInputAction.search);
        await t.pumpAndSettle();
        expect(find.text('考试详情'), findsOneWidget);
        expect(find.text('座位号  16'), findsOneWidget);
        await press(t, find.byTooltip('关闭'));
        expect(find.text('计算机网络[04]'), findsWidgets);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
}
