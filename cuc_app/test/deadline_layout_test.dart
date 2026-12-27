import 'package:cuc_page/app/navigation/campus_shell.dart';
import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'navigation_test.dart' show tap;
import 'support/deadline_fixture.dart';

void main() {
  for (final (width, scale) in [
    (320.0, 1.0),
    (375.0, 1.0),
    (432.0, 1.3),
    (320.0, 1.5),
  ]) {
    testWidgets('long tasks keep complete dates at $width / $scale', (t) async {
      final sync = deadlineFixture();
      addTearDown(sync.dispose);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 760);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        Store(
          model: AppPreferences(),
          child: MaterialApp(
            theme: design(true),
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: CampusShell(sync: sync, onAccount: () {}),
          ),
        ),
      );
      await t.pumpAndSettle();
      await tap(t, '作业');
      final title = find.text(longTaskTitle);
      final stamp = find.text('12/29 23:59');
      expect(stamp, findsOneWidget);
      expect(t.getRect(stamp).left, greaterThan(t.getRect(title).right));
      expect(t.getRect(stamp).right, lessThan(width));
      expect(t.widget<Text>(stamp).semanticsLabel, '2026年12月29日 23:59 截止');
      expect(find.text('12/31 12:00'), findsOneWidget);
      expect(find.text('12/31 18:30'), findsOneWidget);
      await tap(t, '期末项目归档');
      expect(find.textContaining('2027年1月2日'), findsOneWidget);
      expect(find.text('1月2日 08:05 截止'), findsOneWidget);
      expect(find.text('2111030305-数字视频技术[02]'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }
}
