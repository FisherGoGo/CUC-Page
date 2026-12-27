// Render the same CampusShell widgets shipped by both clients. No accounts,
// network, shared preferences, native WebView or imported files.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cuc_page/app/account_gate.dart';
import 'package:cuc_page/app/navigation/campus_bar.dart';
import 'package:cuc_page/app/navigation/campus_shell.dart';
import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/deadline_fixture.dart';
import 'preview_fonts.dart';

Future<void> saveRender(WidgetTester t, GlobalKey board, String name) async {
  final output = Directory('build/design-preview');
  await t.runAsync(() => output.create(recursive: true));
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
  final boundary =
      board.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('${output.path}/$name.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('December deadlines on small and large phones', (t) async {
    await t.runAsync(loadPreviewFonts);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1169, 768);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final board = GlobalKey();
    final keys = [GlobalKey(), GlobalKey(), GlobalKey()];
    const widths = [320.0, 393.0, 432.0];
    final data = [for (final _ in widths) deadlineFixture()];
    for (final sync in data) {
      addTearDown(sync.dispose);
    }
    await t.pumpWidget(
      RepaintBoundary(
        key: board,
        child: ColoredBox(
          color: const Color(0xffe6e7ea),
          child: Row(
            textDirection: TextDirection.ltr,
            children: [
              for (final (i, width) in widths.indexed) ...[
                if (i != 0) const SizedBox(width: 12),
                SizedBox(
                  width: width,
                  key: keys[i],
                  child: MediaQuery(
                    data: MediaQueryData(
                      size: Size(width, 768),
                      textScaler: TextScaler.linear(i == 2 ? 1.35 : 1),
                    ),
                    child: Store(
                      model: AppPreferences(),
                      child: MaterialApp(
                        theme: design(i != 1),
                        debugShowCheckedModeBanner: false,
                        home: CampusShell(sync: data[i], onAccount: () {}),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    for (final (i, key) in keys.indexed) {
      Finder within(String label) =>
          find.descendant(of: find.byKey(key), matching: find.text(label));
      await t.tap(
        find
            .descendant(
              of: find.descendant(
                of: find.byKey(key),
                matching: find.byType(CampusBar),
              ),
              matching: within('作业'),
            )
            .first,
      );
      await t.pumpAndSettle();
      final stamp = within('12/29 23:59');
      final title = within(longTaskTitle);
      expect(t.getRect(stamp).left, greaterThan(t.getRect(title).right));
      final p = t.renderObject<RenderParagraph>(
        find.descendant(of: stamp, matching: find.byType(RichText)),
      );
      double measure(String text) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: p.text.style),
          textDirection: TextDirection.ltr,
          textScaler: p.textScaler,
        )..layout();
        final width = painter.width;
        painter.dispose();
        return width;
      }

      final before = measure('12月29日 23:59'), after = measure('12/29 23:59');
      expect(after, lessThan(before));
      expect(after, lessThanOrEqualTo(t.getSize(stamp).width + 0.5));
      debugPrint(
        'Width ${widths[i]}: date ${before.toStringAsFixed(1)} -> ${after.toStringAsFixed(1)}, saved ${(before - after).toStringAsFixed(1)} logical pixels',
      );
    }
    await saveRender(t, board, 'Deadlines');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('CUC-Page dual layouts, fixed day', (t) async {
    await t.runAsync(loadPreviewFonts);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1774, 887);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final board = GlobalKey(), desktop = GlobalKey(), mobile = GlobalKey();
    final pc = AppPreferences(), android = AppPreferences();
    Widget render(GlobalKey key, double width, AppPreferences data) => SizedBox(
      width: width,
      key: key,
      child: MediaQuery(
        data: MediaQueryData(size: Size(width, 887)),
        child: Store(
          model: data,
          child: Builder(
            builder: (c) => MaterialApp(
              theme: design(c.preferences.dark),
              debugShowCheckedModeBanner: false,
              home: const OfflinePreview(),
            ),
          ),
        ),
      ),
    );
    await t.pumpWidget(
      RepaintBoundary(
        key: board,
        child: ColoredBox(
          color: const Color(0xffebebed),
          child: Row(
            textDirection: TextDirection.ltr,
            children: [
              render(desktop, 1330, pc),
              const SizedBox(width: 12),
              render(mobile, 432, android),
            ],
          ),
        ),
      ),
    );
    Future<void> save(String name) => saveRender(t, board, name);

    Finder inApp(Key key, Finder f) =>
        find.descendant(of: find.byKey(key), matching: f);
    Future<void> both(String label) async {
      for (final key in [desktop, mobile]) {
        final target = label == '作业'
            ? find.descendant(
                of: find.byType(CampusBar),
                matching: find.text(label),
              )
            : find.text(label);
        await t.tap(inApp(key, target).first);
        await t.pumpAndSettle();
      }
    }

    await save('Today');
    await both('课表');
    await save('Schedule');
    await t.tap(inApp(mobile, find.text('周课表')));
    await save('Week');
    pc.setDark(true);
    android.setDark(true);
    await save('Week-Dark');
    await t.tap(inApp(mobile, find.text('日课表')));
    await save('Schedule-Dark');
    android.setDark(false);
    pc.setDark(false);
    await both('作业');
    await save('Tasks');
    await t.tap(inApp(mobile, find.text('分镜脚本')));
    await save('Attachments');
    await t.tap(inApp(mobile, find.byTooltip('关闭')).last);
    await t.pumpAndSettle();
    for (final key in [desktop, mobile]) {
      Finder within(Finder finder) => inApp(key, finder);
      await t.tap(within(find.byTooltip('作业筛选')));
      await t.pumpAndSettle();
      await t.tap(within(find.text('测验')).last);
      await t.tap(within(find.text('应用筛选')));
      await t.pumpAndSettle();
    }
    await save('Filtered');
    await both('清除筛选');
    for (final key in [desktop, mobile]) {
      await t.tap(inApp(key, find.byTooltip('搜索')).first);
      await t.pumpAndSettle();
      await t.enterText(inApp(key, find.byType(TextField)), '计网');
      await t.pumpAndSettle();
    }
    await save('Search');
    for (final key in [desktop, mobile]) {
      await t.tap(inApp(key, find.byTooltip('关闭')).last);
      await t.pumpAndSettle();
    }
    await both('学业');
    await save('MyCourses');
    await both('公告');
    await save('Notices');
    await both('学分进度');
    await save('Progress');
    await both('我的课程');
    await t.tap(inApp(mobile, find.text('计算机网络[04]')).first);
    await save('Courses');
    await both('课程资料');
    await save('Materials');
    await both('路由算法演示.pptx');
    await save('Material-Detail');
    for (final key in [desktop, mobile]) {
      for (int i = 0; i < 2; i++) {
        await t.tap(inApp(key, find.byTooltip('关闭')).last);
        await t.pumpAndSettle();
      }
    }
    await both('学习进度');
    await save('Learning');
    for (final key in [desktop, mobile]) {
      await t.tap(inApp(key, find.byTooltip('关闭')).last);
      await t.pumpAndSettle();
    }
    await both('校园');
    await save('Services');
    await both('空闲教室');
    await save('Rooms');
    await t.tap(inApp(mobile, find.byTooltip('返回上一级')));
    await t.pumpAndSettle();
    await both('实验室开放预约');
    await save('Labs');
    await t.tap(inApp(mobile, find.byTooltip('返回上一级')));
    await t.pumpAndSettle();
    await both('校园卡');
    await save('Card');
    await both('查询近期流水');
    await save('Transactions');
    pc.setDark(true);
    android.setDark(true);
    await both('今天');
    await save('Today-Dark');
    await t.pumpWidget(const SizedBox());
  });
}
