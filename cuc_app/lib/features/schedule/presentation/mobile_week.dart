import 'dart:math' as math;

import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';
import 'package:cuc_page/features/exams/presentation/exam_list.dart';
import 'package:cuc_page/features/schedule/application/week_summary.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/features/schedule/domain/week_slots.dart';
import 'package:cuc_page/features/schedule/presentation/date_marker.dart';
import 'package:cuc_page/features/schedule/presentation/lesson_detail.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/presentation/task_row.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:material_ui/material_ui.dart';

/// Seven columns fit the viewport. The exact period range is also the hit
/// target. There is intentionally no competing horizontal scroll view.
class MobileWeek extends StatelessWidget {
  const MobileWeek({
    super.key,
    required this.sync,
    required this.week,
    required this.day,
    required this.onLesson,
    required this.onDay,
    required this.onTask,
  });
  final CampusData sync;
  final AccountWeek week;
  final int day;
  final ValueChanged<AccountLesson> onLesson;
  final ValueChanged<int> onDay;
  final ValueChanged<Assignment> onTask;

  @override
  Widget build(BuildContext context) {
    final summary = WeekSummary(sync, week);
    final slots = WeekSlot.group(week);
    final count = slots.any((s) => s.last > 10) ? 6 : 5;
    bool inWeek(int? d) => d != null && d >= week.first && d < week.first + 7;
    final deadlines = sync.work
        .where(
          (w) =>
              inWeek(w.day) &&
              (sync.tasks == null || w.pending) &&
              w.closed != true,
        )
        .toList();
    final exams = (sync.exams?.scheduled ?? const <ExamEntry>[])
        .where((e) => inWeek(e.day))
        .toList();
    return LayoutBuilder(
      builder: (ctx, box) {
        final narrow = box.maxWidth < 345;
        final axis = narrow
            ? 33.0
            : box.maxWidth < 390
            ? 37.0
            : 41.0;
        final width = (box.maxWidth - axis) / 7;
        // Fit through period 10 on a normal portrait phone, including system
        // bars. Extra periods, large text and landscape can scroll vertically.
        final largeText = MediaQuery.textScalerOf(context).scale(12) > 13;
        final single = slots.any((slot) => slot.last == slot.first);
        final rowHeight = math.max(
          largeText || single ? 96.0 : 80.0,
          ((box.maxHeight - 74) / count).clamp(0.0, 124.0),
        );
        final line = BorderSide(color: context.line, width: .7);
        final today = sync.today;
        final grid = SizedBox(
          height: rowHeight * count,
          child: Stack(
            children: [
              for (int i = 0; i < count; i++)
                Positioned(
                  left: 0,
                  right: 0,
                  top: i * rowHeight,
                  height: rowHeight,
                  child: Row(
                    children: [
                      SizedBox(
                        width: axis,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              child: Text(
                                '${2 * i + 1}–${2 * i + 2}',
                                style: style(12, weight: bold),
                              ),
                            ),
                            const SizedBox(height: 4),
                            for (final n in [periods[i].start, periods[i].end])
                              FittedBox(
                                child: Text(
                                  time(n),
                                  style: style(
                                    narrow ? 10 : 11,
                                    color: context.muted,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      for (int j = 0; j < 7; j++)
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: week.first + j == today
                                  ? context.tint(context.c.primary, .036)
                                  : null,
                              border: Border(
                                top: line,
                                left: line,
                                bottom: i == count - 1 ? line : BorderSide.none,
                                right: j == 6 ? line : BorderSide.none,
                              ),
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                    ],
                  ),
                ),
              for (final slot in slots)
                Positioned(
                  left: axis + (slot.day - week.first) * width + 1.5,
                  width: width - 3,
                  top: (slot.first - 1) * rowHeight / 2 + 2,
                  height: (slot.last - slot.first + 1) * rowHeight / 2 - 4,
                  child: _WeekCell(
                    slot: slot,
                    sync: sync,
                    onTap: () => slot.count == 1
                        ? onLesson(slot.lesson)
                        : onDay(slot.day),
                  ),
                ),
            ],
          ),
        );
        final pinned = box.maxHeight >= 280;
        final dates = MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.2,
          child: Row(
            children: [
              SizedBox(
                width: axis,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${date(week.first).month}月',
                    style: style(12, color: context.muted),
                  ),
                ),
              ),
              for (int d = week.first; d < week.first + 7; d++)
                Expanded(
                  child: Tap(
                    tip: '${summary.label(d)}，查看日课表',
                    onTap: () => onDay(d),
                    padding: const EdgeInsets.only(top: 6, bottom: 3),
                    child: Column(
                      children: [
                        Text(
                          weekName(d),
                          style: style(
                            12,
                            weight: semi,
                            color: d == day ? context.c.primary : context.muted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        DateMarker(
                          day: d,
                          selected: day,
                          today: today,
                          diameter: 28,
                          fontSize: 14,
                        ),
                        SizedBox(
                          height: 9,
                          child:
                              summary.counts(d).$2 > 0 ||
                                  summary.counts(d).$3 > 0
                              ? Center(
                                  child: Container(
                                    width: 5,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: context.c.primary,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
        final list = ListView(
          primary: false,
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (!pinned) dates,
            if (slots.isNotEmpty)
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.2,
                child: grid,
              )
            else
              emptyNote(context, '这一周没有排课'),
            if (exams.isNotEmpty) ...[
              const SizedBox(height: 18),
              sectionHeading('本周考试', size: 17),
              for (final exam in exams) examTile(context, exam),
            ],
            if (deadlines.isNotEmpty) ...[
              const SizedBox(height: 18),
              sectionHeading(sync.tasks == null ? '本周截止' : '本周待办', size: 17),
              const SizedBox(height: 6),
              for (final task in deadlines)
                TaskRow(sync: sync, item: task, onOpen: onTask, compact: true),
            ],
          ],
        );
        return pinned
            ? Column(
                children: [
                  dates,
                  Expanded(child: list),
                ],
              )
            : list;
      },
    );
  }
}

class _WeekCell extends StatelessWidget {
  const _WeekCell({
    required this.sync,
    required this.slot,
    required this.onTap,
  });
  final CampusData sync;
  final WeekSlot slot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = slot.lesson;
    final overlap = slot.count > 1;
    final color = overlap ? context.red : lessonColor(context, sync, l);
    final active =
        l.day == sync.today && l.start <= sync.minute && sync.minute < l.end;
    final title = overlap ? '${slot.count} 门课重叠' : shortTitle(l.label);
    final caption = overlap ? '查看当天' : l.room;
    final hint = [
      fullDay(slot.day),
      for (final item in slot.items)
        joined([item.label, item.hours, item.room, lessonChange(sync, item)]),
      if (overlap) '打开日课表查看全部课程',
    ].join('，');
    return Semantics(
      label: hint,
      button: true,
      onTap: onTap,
      excludeSemantics: true,
      child: Tap(
        onTap: onTap,
        tip: hint,
        radius: 5,
        fill: context.tint(color, active ? .22 : .115),
        border: active ? BorderSide(color: color, width: 1.5) : null,
        child: LayoutBuilder(
          builder: (context, box) {
            final tiny = box.maxWidth < 41;
            final font = tiny
                ? 11.0
                : box.maxWidth < 55
                ? 12.0
                : 14.0;
            final single = box.maxHeight < 65;
            final lineHeight =
                MediaQuery.textScalerOf(context).scale(font) * 1.21;
            final maxLines = ((box.maxHeight - 8) / lineHeight).floor();
            final roomLines = single ? 0 : 2;
            // Four Han characters in a three-character column read better
            // as two equal lines than a dangling final character.
            final glyph = MediaQuery.textScalerOf(context).scale(font);
            final balance =
                !single &&
                box.maxWidth - 4 < 4 * glyph &&
                RegExp(r'^[\u3400-\u9fff]{4}$').hasMatch(title);
            return Padding(
              padding: EdgeInsets.symmetric(
                vertical: 3,
                horizontal: box.maxWidth < 48 ? .75 : 2,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: balance ? glyph * 2.35 : double.infinity,
                      ),
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: math.max(1, maxLines - roomLines),
                        overflow: TextOverflow.ellipsis,
                        style: style(font, height: 1.2, weight: bold),
                      ),
                    ),
                  ),
                  if (!single) ...[
                    const SizedBox(height: 3),
                    Text(
                      caption,
                      textAlign: TextAlign.center,
                      style: style(
                        font - 1,
                        weight: semi,
                        color: color,
                        height: 1.16,
                      ),
                      maxLines: roomLines,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
