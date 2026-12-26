import 'dart:math' as math;

import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/schedule/application/schedule_controller.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/features/schedule/presentation/date_marker.dart';
import 'package:cuc_page/features/schedule/presentation/lesson_block.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/pane_list.dart';
import 'package:material_ui/material_ui.dart';

class WeekGrid extends StatelessWidget {
  const WeekGrid({
    super.key,
    required this.sync,
    required this.controller,
    required this.week,
    required this.days,
    required this.selected,
    required this.onOpen,
  });
  final CampusData sync;
  final ScheduleController controller;
  final AccountWeek week;
  final int days;
  final AccountLesson? selected;
  final ValueChanged<AccountLesson> onOpen;
  @override
  Widget build(BuildContext context) {
    final day = controller.activeDay(sync);
    final today = sync.today;
    final minute = sync.minute;
    final count = week.items.any((l) => l.lastPeriod > 10) ? 6 : 5;
    final start = week.first;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (ctx, box) {
        // A seven-day week should still fit next to the details pane in
        // the default Windows window. Keep horizontal scroll for large text.
        final axis = (days == 7 ? 64.0 : 72.0) * math.max(1.0, scale / 1.15);
        final h = math.max(
          104.0 * math.max(scale, 1.0),
          (box.maxHeight - 120) / count,
        );
        final cw = math.max(
          (days == 7 ? 80.0 : 100.0) * math.max(scale, 1.0),
          (box.maxWidth - axis) / days,
        );
        final full = cw * days + axis;
        final border = BorderSide(color: ctx.line, width: .8);
        final nowLine =
            week.first == monday(today) &&
            today < week.first + days &&
            minute >= periods.first.start &&
            minute <= periods[count - 1].end;
        double y = 0;
        for (final p in periods.take(count)) {
          y += ((minute - p.start) / (p.end - p.start)).clamp(0, 1) * h;
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: full,
            child: PaneList(
              padding: const EdgeInsets.only(bottom: 14),
              children: [
                Row(
                  children: [
                    SizedBox(width: axis),
                    for (int d = start; d < start + days; d++)
                      SizedBox(
                        width: cw,
                        child: Tap(
                          tip: fullDay(d),
                          onTap: () => controller.selectDay(sync, d),
                          child: Column(
                            children: [
                              Text(
                                '周${weekName(d)}',
                                style: style(16, color: context.muted),
                              ),
                              const SizedBox(height: 5),
                              DateMarker(
                                day: d,
                                selected: day,
                                today: today,
                                diameter: 38,
                                fontSize: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 9),
                SizedBox(
                  height: h * count,
                  child: Stack(
                    children: [
                      for (int i = 0; i < count; i++)
                        Positioned(
                          top: h * i,
                          left: 0,
                          width: full,
                          height: h,
                          child: Row(
                            children: [
                              SizedBox(
                                width: axis,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 17,
                                  ),
                                  child: Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        time(periods[i].start),
                                        style: style(15, weight: semi),
                                      ),
                                      small(
                                        time(periods[i].end),
                                        context,
                                        size: 15,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              for (int j = 0; j < days; j++)
                                Container(
                                  width: cw,
                                  height: h,
                                  decoration: BoxDecoration(
                                    border: Border(
                                      left: border,
                                      top: border,
                                      right: j == days - 1
                                          ? border
                                          : BorderSide.none,
                                      bottom: i == count - 1
                                          ? border
                                          : BorderSide.none,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      for (final l in week.items)
                        Positioned(
                          left: axis + cw * (l.day - start) + 4,
                          top: l.slot * h + 4,
                          width: cw - 8,
                          height: h * ((l.lastPeriod + 1) ~/ 2 - l.slot) - 8,
                          child: LessonBlock(
                            sync: sync,
                            lesson: l,
                            onOpen: onOpen,
                            selected: selected?.eventKey == l.eventKey,
                          ),
                        ),
                      if (nowLine) ...[
                        Positioned(
                          left: 0,
                          right: 0,
                          top: y - 1,
                          child: IgnorePointer(
                            child: Container(
                              height: 2,
                              color: context.c.primary,
                            ),
                          ),
                        ),
                        Positioned(
                          left: axis + cw * (today - start) - 5,
                          top: y - 5,
                          child: IgnorePointer(
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: context.c.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: (y - 12).clamp(0, h * count - 24),
                          child: IgnorePointer(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: context.c.primary,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                time(minute),
                                style: style(
                                  13,
                                  color: context.c.onPrimary,
                                  weight: bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
