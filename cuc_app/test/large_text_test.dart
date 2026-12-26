import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'navigation_test.dart' show showApp, press, tap;

void main() {
  for (final (size, scale) in [
    (const Size(320, 640), 1.5),
    (const Size(390, 844), 2.0),
    (const Size(850, 670), 1.4),
    (const Size(1220, 740), 1.6),
  ]) {
    testWidgets('large text navigation at $size / $scale', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await showApp(t, size);
      await tap(t, '日程');
      await tap(t, '考试');
      await tap(t, '任务');
      await press(t, find.byTooltip('任务筛选'));
      await tap(t, '应用筛选');
      await tap(t, '学业');
      await tap(t, '本学期课程');
      await press(t, find.byTooltip('账号与同步'));
      expect(find.text('减少动效'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }
}
