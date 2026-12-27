import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/schedule/application/day_selection.dart';
import 'package:cuc_page/features/schedule/application/schedule_controller.dart';
import 'package:cuc_page/features/schedule/application/week_summary.dart';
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
    this.day,
  });
  final CampusData sync;
  final AccountWeek week;
  final DaySelection controller;
  final bool arrows;
  final int? day;
  @override
  Widget build(BuildContext context) {
    final selected = day ?? controller.activeDay(sync);
    final summary = WeekSummary(sync, week);
    return Padding(
      padding: EdgeInsets.only(
        bottom: context.wide ? 16 : 9,
        top: context.wide ? 5 : 4,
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
                  tip: summary.label(d),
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
                      const SizedBox(height: 3),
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
                      DayMarks(summary: summary, day: d),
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

class DayMarks extends StatelessWidget {
  const DayMarks({super.key, required this.summary, required this.day});
  final WeekSummary summary;
  final int day;
  @override
  Widget build(BuildContext context) {
    final (lessons, deadlines, exams) = summary.counts(day);
    return SizedBox(
      height: 11,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (lessons > 0)
            Container(
              height: 3,
              width: 5 + lessons.clamp(1, 4) * 3.0,
              decoration: BoxDecoration(
                color: context.colorOf(0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          if (deadlines > 0 || exams > 0)
            Padding(
              padding: EdgeInsets.only(left: lessons > 0 ? 3 : 0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.c.primary,
                ),
                child: const SizedBox.square(dimension: 5),
              ),
            ),
        ],
      ),
    );
  }
}

class ScheduleTabs extends StatelessWidget {
  const ScheduleTabs(this.controller, {super.key});
  final ScheduleController controller;
  @override
  Widget build(BuildContext context) {
    if (context.wide) {
      return lineTabs(
        context,
        const ['周课表', '考试'],
        controller.exams ? 1 : 0,
        (v) => controller.setExams(v == 1),
      );
    }
    final prefs = context.preferences;
    final weekly = controller.weekView(prefs.weekView);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: lineTabs(
        context,
        const ['日课表', '周课表', '考试'],
        controller.exams
            ? 2
            : weekly
            ? 1
            : 0,
        (v) {
          if (v != 2) {
            controller.setWeekView(v == 1);
            prefs.setWeekView(v == 1);
          }
          controller.setExams(v == 2);
        },
      ),
    );
  }
}
