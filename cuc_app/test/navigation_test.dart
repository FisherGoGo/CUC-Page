import 'package:cuc_page/app/campus_app.dart';
import 'package:cuc_page/app/navigation/campus_bar.dart';
import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showApp(WidgetTester t, Size size, {bool dark = false}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(CampusApp(model: AppPreferences()..setDark(dark)));
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pumpAndSettle();
  await t.tap(f.first);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> tap(WidgetTester t, String label) => press(
  t,
  label == '作业'
      ? find.descendant(of: find.byType(CampusBar), matching: find.text(label))
      : find.text(label),
);

void main() {
  for (final size in [
    const Size(320, 640),
    const Size(393, 852),
    const Size(850, 670),
    const Size(1050, 700),
    const Size(1330, 887),
  ]) {
    testWidgets(
      'One week navigator, course assignments and academic groups at $size',
      (t) async {
        await showApp(t, size, dark: size.width == 393 || size.width == 1050);
        expect(find.text('课程'), findsNothing);
        expect(find.text('计算机网络[04]'), findsWidgets);
        await tap(t, '课表');
        await press(t, find.byTooltip('下一周'));
        expect(find.text('第12周'), findsOneWidget);
        await tap(t, '回到本周');
        expect(find.text('第11周'), findsOneWidget);
        await tap(t, '第11周');
        await tap(t, '第 12 周');
        expect(find.text('第12周'), findsOneWidget);
        await tap(t, '回到本周');
        if (size.width < 1050) await tap(t, '计算机网络[04]');
        await tap(t, '查看课程');
        if (find.text('30%').evaluate().isEmpty) {
          await t.drag(find.text('考勤'), const Offset(0, -320));
          await t.pumpAndSettle();
        }
        expect(find.text('计分组成'), findsOneWidget);
        expect(find.text('30%'), findsOneWidget);
        expect(find.text('课程资料'), findsOneWidget);
        if (find.text('本课作业与测验').evaluate().isEmpty) {
          await t.drag(find.text('计分组成'), const Offset(0, 440));
          await t.pumpAndSettle();
        }
        await tap(t, '本课作业与测验');
        expect(find.text('网络实验报告'), findsWidgets);
        expect(find.text('分镜脚本'), findsNothing);
        expect(find.text('网络层练习'), findsNothing);
        await tap(t, '已关闭');
        expect(find.text('网络层练习'), findsWidgets);
        expect(find.text('网络实验报告'), findsNothing);
        await press(
          t,
          size.width < 850 ? find.text('作业').last : find.text('作业').first,
        );
        expect(find.text('分镜脚本'), findsWidgets);
        if (size.width < 850) await tap(t, '分镜脚本');
        expect(find.textContaining('仅在本机记录'), findsOneWidget);
        await tap(t, '标记为已处理');
        expect(find.text('撤销已处理'), findsOneWidget);
        await tap(t, '撤销已处理');
        if (size.width < 850) await press(t, find.byTooltip('关闭'));
        await tap(t, '学业');
        await tap(t, '学分进度');
        expect(find.textContaining('45.5', findRichText: true), findsWidgets);
        expect(find.text('专业核心课程组'), findsNothing);
        await tap(t, '专业教育类');
        expect(find.text('专业核心课程组'), findsOneWidget);
        await tap(t, '仅未达标');
        expect(find.text('通识选修类'), findsNothing);
        expect(find.text('专业实践'), findsNothing);
        await press(t, find.byTooltip('搜索课程组'));
        await t.enterText(find.byType(TextField), '专业核心');
        await t.pumpAndSettle();
        expect(find.text('专业核心课程组'), findsOneWidget);
        expect(find.text('实践与创新创业类'), findsNothing);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'phone day swipe, week swipe and search open the intended target',
    (t) async {
      await showApp(t, const Size(393, 852));
      await tap(t, '课表');
      await t.fling(find.text('计算机网络[04]'), const Offset(-240, 0), 900);
      await t.pumpAndSettle();
      expect(find.text('第11周'), findsOneWidget);
      expect(find.text('操作系统[01]'), findsOneWidget);
      await tap(t, '周课表');
      await t.fling(find.text('计算机网络').first, const Offset(-240, 0), 900);
      await t.pumpAndSettle();
      expect(find.text('第12周'), findsOneWidget);
      await press(t, find.byTooltip('搜索'));
      await t.enterText(find.byType(TextField), '模型分析');
      await t.pumpAndSettle();
      await press(t, find.text('模型分析').last);
      expect(find.text('作业详情'), findsOneWidget);
      expect(find.text('2111030325-自然语言理解与生成[01]'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('desktop calendar keys work before the first mouse click', (
    t,
  ) async {
    await showApp(t, const Size(1300, 830));
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.digit2);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    expect(find.text('周课表'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.pageUp);
    await t.pumpAndSettle();
    expect(find.text('第10周'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.home);
    await t.pumpAndSettle();
    expect(find.text('第11周'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
