import 'package:cuc_page/app/campus_app.dart';
import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/pane_list.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  testWidgets('window controls, drag zones and tabs stay independent', (
    t,
  ) async {
    const channel = MethodChannel('cn.cuchelper/window');
    final actions = <String>[];
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      actions.add(call.method);
      return call.method == 'maximized' ? false : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1300, 830);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final prefs = AppPreferences();
    await t.pumpWidget(CampusApp(model: prefs));
    await t.pumpAndSettle();
    expect(actions, ['maximized']);
    await t.tap(find.byTooltip('最小化'));
    await t.tap(find.byTooltip('最大化'));
    await t.tap(find.byTooltip('关闭窗口'));
    await t.pumpAndSettle();
    expect(actions.skip(1), ['minimize', 'toggleMaximize', 'close']);
    const blank = Offset(750, 44);
    await t.tapAt(blank);
    await t.pump(const Duration(milliseconds: 80));
    await t.tapAt(blank);
    await t.pumpAndSettle();
    expect(actions.last, 'toggleMaximize');
    await t.dragFrom(blank, const Offset(50, 5), kind: PointerDeviceKind.mouse);
    await t.pumpAndSettle();
    expect(actions.last, 'move');
    await t.tap(find.text('课表'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('下一周'));
    await t.pumpAndSettle();
    expect(find.text('第12周'), findsOneWidget);
    expect(
      t.getTopRight(find.text('周日').first).dx,
      lessThan(t.getTopLeft(find.text('课程详情').first).dx),
    );
    await t.tap(find.byTooltip('搜索'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byTooltip('关闭窗口'), findsOneWidget);
    await t.tap(find.byTooltip('关闭').hitTestable());
    await t.pumpAndSettle();
    prefs.setDark(true);
    for (final size in [
      const Size(880, 620),
      const Size(1110, 740),
      const Size(1690, 862),
    ]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(
        t.getTopRight(find.byTooltip('搜索')).dx,
        lessThan(t.getTopLeft(find.byTooltip('最小化')).dx),
      );
      await t.tap(find.text('考试').first);
      await t.pumpAndSettle();
      await t.tap(find.text('周课表').first);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
    await t.tap(find.text('学业').first);
    await t.pumpAndSettle();
    await t.tap(find.text('我的课程'));
    await t.pumpAndSettle();
    expect(find.text('我的课程'), findsOneWidget);
    expect(actions, [
      'maximized',
      'minimize',
      'toggleMaximize',
      'close',
      'toggleMaximize',
      'move',
    ]);
    await t.pumpWidget(const SizedBox());
  }, variant: windows);

  testWidgets(
    'wheel steps ease, accumulate, reverse and respect reduced motion',
    (t) async {
      Future<void> render(bool reduced) => t.pumpWidget(
        MaterialApp(
          theme: design(false),
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: Scaffold(
              body: PaneList(
                children: List.generate(
                  40,
                  (i) => SizedBox(height: 70, child: Text('item $i')),
                ),
              ),
            ),
          ),
        ),
      );
      await render(false);
      final position = t
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      Future<void> scroll(double delta) async {
        await t.sendEventToBinding(
          PointerScrollEvent(
            position: const Offset(100, 100),
            kind: PointerDeviceKind.mouse,
            scrollDelta: Offset(0, delta),
          ),
        );
        await t.pump();
      }

      await scroll(100);
      await t.pump(const Duration(milliseconds: 40));
      expect(position.pixels, allOf(greaterThan(0), lessThan(100)));
      await scroll(100);
      await t.pumpAndSettle();
      expect(position.pixels, closeTo(200, .1));
      await scroll(120);
      await t.pump(const Duration(milliseconds: 20));
      final turn = position.pixels;
      await scroll(-80);
      await t.pumpAndSettle();
      expect(position.pixels, closeTo(turn - 80, .1));
      await render(true);
      final before = position.pixels;
      await scroll(100);
      expect(position.pixels, closeTo(before + 100, .1));
      await t.pumpWidget(const SizedBox());
    },
    variant: windows,
  );
}
