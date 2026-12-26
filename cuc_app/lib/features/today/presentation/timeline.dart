import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/courses/presentation/course_name.dart';
import 'package:cuc_page/features/exams/presentation/exam_list.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/features/schedule/presentation/lesson_detail.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/presentation/task_detail.dart';
import 'package:cuc_page/features/today/application/day_agenda.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:material_ui/material_ui.dart';

double _columnWidth(BuildContext context) => context.wide
    ? 120
    : context.pageWidth >= 400
    ? 104
    : 82;
Widget timelineMoment(
  BuildContext context,
  String start,
  Widget child, {
  String? end,
  Color? color,
  bool flag = false,
  bool muted = false,
}) {
  final col = _columnWidth(context);
  return Stack(
    children: [
      Positioned(
        left: col,
        top: 0,
        bottom: 0,
        width: 1.2,
        child: ColoredBox(color: context.c.outlineVariant),
      ),
      Positioned(
        left: col - (color != null ? 4 : 6),
        top: context.wide ? 44 : 33,
        child: Container(
          height: color != null ? 60 : 2,
          width: color != null ? 9 : 13,
          decoration: BoxDecoration(
            color: color ?? context.c.outline,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
      Padding(
        padding: EdgeInsets.symmetric(
          vertical: muted ? (context.wide ? 22 : 14) : (context.wide ? 26 : 19),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: col,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    start,
                    style: style(
                      muted
                          ? 15
                          : context.wide
                          ? 26
                          : context.pageWidth >= 400
                          ? 22
                          : 19,
                      weight: muted ? semi : bold,
                      color: muted ? context.muted : null,
                    ),
                  ),
                  if (end != null)
                    Text(
                      end,
                      style: style(
                        context.wide ? 21 : 17,
                        color: context.muted,
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(width: context.wide ? 35 : 26),
            if (flag) ...[
              Icon(Icons.outlined_flag_rounded, size: context.wide ? 23 : 19),
              gap,
            ],
            Expanded(child: child),
          ],
        ),
      ),
    ],
  );
}

Widget timelineCursor(BuildContext context, String text, int minute) {
  final col = _columnWidth(context);
  return Padding(
    padding: EdgeInsets.only(top: context.wide ? 12 : 5),
    child: Stack(
      children: [
        Positioned(
          left: col,
          top: 0,
          bottom: 0,
          width: 1.2,
          child: ColoredBox(color: context.line),
        ),
        Column(
          children: [
            Padding(
              padding: EdgeInsets.only(left: col + 26, right: 5),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  text,
                  style: style(
                    context.wide ? 19 : 16,
                    weight: semi,
                    color: context.c.primary,
                  ),
                ),
              ),
            ),
            Row(
              children: [
                SizedBox(
                  width: col - 7,
                  child: Text(
                    time(minute),
                    style: style(
                      context.wide ? 26 : 21,
                      color: context.c.primary,
                      weight: bold,
                    ),
                  ),
                ),
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.c.primary,
                  ),
                ),
                Expanded(child: Container(height: 2, color: context.c.primary)),
              ],
            ),
          ],
        ),
      ],
    ),
  );
}

Widget timelineLesson(
  BuildContext context,
  CampusData sync,
  AccountLesson l,
  bool focus,
  ValueChanged<AccountLesson> showLesson,
) {
  final change = lessonChange(sync, l);
  return Tap(
    onTap: () => showLesson(l),
    child: timelineMoment(
      context,
      time(l.start),
      end: time(l.end),
      color: context.night ? const Color(0xffa5d6ff) : const Color(0xff80baff),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          courseName(
            context,
            l.label,
            context.wide
                ? focus
                      ? 28
                      : 26
                : focus
                ? 23
                : 20,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.place_outlined, size: context.wide ? 23 : 19),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  l.room,
                  style: style(
                    context.wide ? 20 : 16,
                    weight: focus ? semi : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          if (change.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.swap_horiz_rounded,
                  color: context.c.primary,
                  size: 19,
                ),
                gap,
                Expanded(
                  child: Text(
                    context.wide
                        ? change.startsWith('原教室 ')
                              ? '教室由 ${change.substring(4)} 调至 ${l.room}'
                              : change
                        : change.contains('教室')
                        ? '教室有变动'
                        : '排课变动',
                    style: style(
                      context.wide ? 17 : 15,
                      color: context.c.primary,
                      weight: semi,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}

Widget _deadline(
  BuildContext context,
  CampusData sync,
  Assignment item,
  ValueChanged<Assignment> openTask,
) {
  final done = sync.handled.contains(item.key);
  return Tap(
    onTap: () => openTask(item),
    onLongPress: () => markTask(context, sync, item),
    child: timelineMoment(
      context,
      clock(item.due!),
      flag: true,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${item.title}${context.wide ? "截止" : ""}',
            style: style(
              context.wide ? 20 : 17,
              weight: bold,
              color: done ? context.muted : null,
            ),
          ),
          if (!context.wide || done)
            Text(
              joined([
                shortTitle(item.course),
                '${item.kind}截止',
                if (done) '已处理',
              ]),
              style: style(13, color: context.muted),
            ),
        ],
      ),
    ),
  );
}

Widget timelineEvent(
  BuildContext context,
  CampusData sync,
  AgendaEvent event, {
  required AccountLesson? next,
  required ValueChanged<AccountLesson> showLesson,
  required ValueChanged<Assignment> openTask,
}) {
  switch (event) {
    case ClassEvent(:final lesson):
      return timelineLesson(context, sync, lesson, lesson == next, showLesson);
    case DeadlineEvent(:final item):
      return _deadline(context, sync, item, openTask);
    case FreePeriod(:final minutes):
      return timelineMoment(
        context,
        '',
        muted: true,
        Text(
          '空档  ${duration(minutes)}',
          style: style(context.wide ? 17 : 14, color: context.muted),
        ),
      );
    case ExamEvent(exam: final r):
      final start = r.start;
      return Tap(
        onTap: () => showExam(context, r),
        child: timelineMoment(
          context,
          start == null ? '考试' : time(start),
          color: context.c.primary,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('考试 · ${r.title}', style: style(18, weight: bold)),
              Text(r.summary, style: style(15)),
            ],
          ),
        ),
      );
  }
}
