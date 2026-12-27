import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/exams/presentation/exam_list.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/features/schedule/presentation/free_period.dart';
import 'package:cuc_page/features/schedule/presentation/lesson_detail.dart';
import 'package:cuc_page/features/today/application/day_agenda.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:material_ui/material_ui.dart';

double _axis(BuildContext context) => context.wide
    ? 100
    : context.pageWidth < 370
    ? 63
    : 76;

/// Start/end times align with titles/places. Free periods lead directly
/// to the room query on the date being viewed.
class AgendaLine extends StatelessWidget {
  const AgendaLine({
    super.key,
    required this.event,
    required this.sync,
    required this.agenda,
    required this.onLesson,
    required this.onRooms,
  });
  final AgendaEvent event;
  final CampusData sync;
  final DayAgenda agenda;
  final ValueChanged<AccountLesson> onLesson;
  final RoomShortcut onRooms;

  @override
  Widget build(BuildContext context) {
    final wide = context.wide;
    final axis = _axis(context);
    if (event case final FreePeriod period) {
      return FreePeriodRow(
        agenda,
        period,
        inset: axis + 4,
        onRooms: agenda.selected >= sync.today ? onRooms : null,
      );
    }
    late final String title, start, end, room, note, state;
    late final Color color;
    late final bool past, focus;
    late final VoidCallback open;
    switch (event) {
      case ClassEvent(:final lesson):
        title = splitTitle(lesson.label).$2;
        start = time(lesson.start);
        end = time(lesson.end);
        room = lesson.room;
        note = changeLabel(sync, lesson);
        color = lessonColor(context, sync, lesson);
        past = agenda.current && lesson.end <= agenda.minute;
        focus = agenda.current && agenda.next == lesson;
        state = past
            ? '已结束'
            : focus
            ? agenda.upcoming!
            : '';
        open = () => onLesson(lesson);
      case ExamEvent(:final exam):
        title = '考试 · ${exam.title}';
        start = exam.start == null ? '待定' : time(exam.start!);
        end = exam.end == null ? '' : time(exam.end!);
        room = joined([
          if (exam.start == null || exam.end == null) exam.timeLabel,
          exam.room.isEmpty ? '考场待定' : exam.room,
          if (exam.seat.isNotEmpty) '座位 ${exam.seat}',
        ]);
        note = '';
        color = context.red;
        past = agenda.current && exam.end != null && exam.end! <= agenda.minute;
        focus = false;
        state = past ? '已结束' : '';
        open = () => showExam(context, exam);
      case FreePeriod() || DeadlineEvent():
        return const SizedBox.shrink();
    }
    final ink = past ? context.muted : context.c.onSurface;
    final place = !past && note.isNotEmpty ? context.c.primary : ink;
    final spacing = wide ? 18.0 : 11.0;
    return Tap(
      onTap: open,
      padding: EdgeInsets.symmetric(vertical: spacing),
      child: Stack(
        children: [
          Positioned(
            top: 3,
            bottom: 3,
            left: axis,
            width: 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: past ? context.line : color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: axis - 7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        start,
                        style: style(wide ? 24 : 18, weight: bold, color: ink),
                      ),
                    ),
                    if (end.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          end,
                          style: style(wide ? 17 : 14, color: context.muted),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: wide ? 32 : 23),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          style: style(
                            wide ? 23 : 17,
                            weight: bold,
                            color: ink,
                          ),
                        ),
                        if (state.isNotEmpty)
                          Text(
                            state,
                            style: style(
                              wide ? 15 : 12,
                              weight: semi,
                              color: focus ? context.c.primary : context.muted,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 12,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.place_outlined,
                              size: wide ? 21 : 17,
                              color: place,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                room,
                                style: style(
                                  wide ? 18 : 14,
                                  color: place,
                                  weight: focus || note.isNotEmpty
                                      ? semi
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (note.isNotEmpty)
                          Text(
                            note,
                            style: style(wide ? 15 : 13, color: context.muted),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (wide)
                Icon(
                  Icons.chevron_right_rounded,
                  color: context.muted,
                  size: 19,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
