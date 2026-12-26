import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/schedule/application/day_selection.dart';
import 'package:cuc_page/features/schedule/application/schedule_controller.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/presentation/date_marker.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

Future<void> chooseWeek(
  BuildContext context,
  CampusData sync,
  DaySelection controller,
) async {
  final index = controller.activeDay(sync);
  final result = await panel<int>(
    context,
    '跳转到教学周',
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final wk in sync.calendar)
          Tap(
            onTap: () => Navigator.pop(context, wk.first),
            fill: wk.first == monday(index)
                ? context.c.primaryContainer
                : context.c.surfaceContainerLow,
            child: SizedBox(
              width: 96,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  children: [
                    Text(
                      '第 ${wk.week} 周',
                      style: style(
                        15,
                        weight: semi,
                        color: wk.first == monday(index)
                            ? context.c.primary
                            : null,
                      ),
                    ),
                    small(dayName(wk.first), context),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
  if (context.mounted && result != null) {
    controller.selectDay(sync, result + index - monday(index));
  }
}

class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.sync,
    required this.week,
    required this.controller,
    this.arrows = false,
  });
  final CampusData sync;
  final AccountWeek week;
  final DaySelection controller;
  final bool arrows;
  @override
  Widget build(BuildContext context) {
    final selected = controller.activeDay(sync);
    return Padding(
      padding: EdgeInsets.only(
        bottom: context.wide ? 26 : 19,
        top: context.wide ? 5 : 10,
      ),
      child: Row(
        children: [
          if (arrows)
            Tool(
              Icons.chevron_left,
              '上一周',
              sync.weekAt(week.first - 7) != null
                  ? () => controller.shift(sync, -7)
                  : null,
              box: 30,
            ),
          for (int d = week.first; d < week.first + 7; d++)
            Expanded(
              child: Semantics(
                selected: d == selected,
                child: Tap(
                  onTap: () => controller.selectDay(sync, d),
                  tip: fullDay(d),
                  child: Column(
                    children: [
                      Text(
                        weekName(d),
                        style: style(
                          context.wide ? 16 : 13,
                          color: d == selected
                              ? context.c.primary
                              : context.muted,
                          weight: semi,
                        ),
                      ),
                      const SizedBox(height: 5),
                      DateMarker(
                        day: d,
                        selected: selected,
                        today: sync.today,
                        diameter: context.wide
                            ? 42
                            : context.pageWidth >= 400
                            ? 38
                            : 34,
                        fontSize: context.wide ? 18 : 16,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (arrows)
            Tool(
              Icons.chevron_right,
              '下一周',
              sync.weekAt(week.first + 7) != null
                  ? () => controller.shift(sync, 7)
                  : null,
              box: 30,
            ),
        ],
      ),
    );
  }
}

class WeekSwipe extends StatelessWidget {
  const WeekSwipe({
    super.key,
    required this.child,
    required this.controller,
    required this.sync,
  });
  final Widget child;
  final DaySelection controller;
  final CampusData sync;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onHorizontalDragEnd: (e) {
      final speed = e.primaryVelocity ?? 0;
      if (speed.abs() > 100) controller.shift(sync, speed < 0 ? 7 : -7);
    },
    child: child,
  );
}

class ScheduleTabs extends StatelessWidget {
  const ScheduleTabs(this.controller, {super.key});
  final ScheduleController controller;
  @override
  Widget build(BuildContext context) => lineTabs(
    context,
    const ['课表', '考试'],
    controller.exams ? 1 : 0,
    (v) => controller.setExams(v == 1),
  );
}
