import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/exams/presentation/exam_list.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/features/schedule/presentation/lesson_detail.dart';
import 'package:cuc_page/features/schedule/presentation/week_picker.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/presentation/deadline.dart';
import 'package:cuc_page/features/tasks/presentation/task_detail.dart';
import 'package:cuc_page/features/tasks/presentation/task_row.dart';
import 'package:cuc_page/features/today/application/day_agenda.dart';
import 'package:cuc_page/features/today/application/today_controller.dart';
import 'package:cuc_page/features/today/presentation/timeline.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:cuc_page/shared/widgets/pane_list.dart';
import 'package:material_ui/material_ui.dart';

class TodayPage extends StatelessWidget {
  const TodayPage({
    super.key,
    required this.sync,
    required this.controller,
    required this.onTask,
    required this.onTasks,
    required this.onExams,
    required this.onCourse,
    required this.onSchedule,
  });
  final CampusData sync;
  final TodayController controller;
  final ValueChanged<Assignment> onTask;
  final VoidCallback onTasks, onExams;
  final ValueChanged<String> onCourse;
  final ValueChanged<int> onSchedule;

  @override
  Widget build(BuildContext context) {
    final selected = controller.activeDay(sync);
    final showPast = controller.showPast;
    final processed = context.wide && controller.processed;
    final agenda = DayAgenda(sync, selected, processed: processed);
    final DayAgenda(
      :week,
      :current,
      :pending,
      :passed,
      :next,
      :upcoming,
      :tomorrow,
      :others,
      :later,
    ) = agenda;
    void showLesson(AccountLesson l) =>
        showLessonSheet(context, sync, l, onCourse: onCourse, onTask: onTask);
    final main = <Widget>[
      if (week != null)
        WeekStrip(
          sync: sync,
          week: week,
          controller: controller,
          arrows: context.wide,
        ),
      if (sync.alerts.isNotEmpty &&
          current &&
          !sync.alerts.entries.every(
            (e) => pending.any((l) => l.eventKey == e.key),
          ))
        noticeLine(
          context,
          '${sync.alerts.length} 项日程变动 · 查看详情',
          () => showChanges(context, sync),
        ),
      if (!current)
        Row(
          children: [
            Expanded(
              child: Text(fullDay(selected), style: style(18, weight: semi)),
            ),
            actionLink(
              context,
              '回到今天',
              () => controller.selectDay(sync, sync.today),
            ),
          ],
        ),
      if (sync.week == null)
        emptyNote(context, '今天的课表尚未同步')
      else if (week == null)
        emptyNote(context, '本周课表尚未更新，可在日程中查看上次同步的课表。')
      else if (current && upcoming != null)
        timelineCursor(context, upcoming, agenda.minute)
      else if (pending.isEmpty)
        sectionHeading(
          passed.isEmpty ? '当天没有排课' : '今天的课已结束',
          size: 18,
          action: actionLink(context, '周课表', () => onSchedule(selected)),
        ),
      if (showPast)
        for (final l in passed)
          timelineLesson(context, sync, l, false, showLesson),
      for (final event in agenda.events)
        timelineEvent(
          context,
          sync,
          event,
          next: next,
          showLesson: showLesson,
          openTask: onTask,
        ),
      if (current && next == null && tomorrow != null) ...[
        const Divider(),
        summaryTile(
          context,
          Icon(Icons.wb_sunny_outlined, color: context.c.primary),
          '明天 ${time(tomorrow.start)}  ${tomorrow.label}',
          tomorrow.room,
          () => showLesson(tomorrow),
        ),
      ],
      if (passed.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: actionLink(
            context,
            showPast ? '收起已结束课程' : '已结束 ${passed.length} 门课',
            controller.togglePast,
            icon: showPast ? Icons.expand_less : Icons.expand_more,
            color: context.muted,
            arrow: false,
          ),
        ),
    ];
    final other = <Widget>[
      if (context.wide) ...[
        sectionHeading(
          '近期任务',
          size: 24,
          action: actionLink(context, '全部任务', onTasks, size: 17),
        ),
        const SizedBox(height: 6),
        lineTabs(
          context,
          const ['未处理', '已处理'],
          processed ? 1 : 0,
          (i) => controller.setProcessed(i == 1),
        ),
        const Divider(),
      ] else
        const Divider(height: 22),
      if (sync.tasks == null && sync.book == null)
        emptyNote(context, '畅课任务尚未同步')
      else if (others.isEmpty && context.wide)
        emptyNote(context, processed ? '暂无已处理的后续任务' : '暂无其他待办')
      else
        for (final w in others.take(
          context.wide
              ? 4
              : next == null
              ? 3
              : 1,
        )) ...[
          if (context.wide)
            TaskRow(sync: sync, item: w, onOpen: onTask, compact: true)
          else
            Tap(
              onTap: () => onTask(w),
              onLongPress: () => markTask(context, sync, w),
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Text(
                    w.listDeadline(sync.today),
                    semanticsLabel: w.spokenDeadline,
                    style: style(14, weight: semi, color: context.muted),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(w.title, style: style(16, weight: semi)),
                  ),
                  const Icon(Icons.chevron_right, size: 18),
                ],
              ),
            ),
          if (context.wide) const Divider(indent: 44),
        ],
      if (later.isNotEmpty &&
          (context.wide || later.first.day! - sync.today <= 3)) ...[
        SizedBox(height: context.wide ? 40 : 12),
        sectionHeading(
          '近期考试',
          size: context.wide ? 23 : 18,
          action: actionLink(context, '考试安排', onExams),
        ),
        for (final r in later.take(context.wide ? 2 : 1))
          summaryTile(
            context,
            Text(dayName(r.day!), style: style(15, weight: semi)),
            r.title,
            r.summary,
            () => showExam(context, r),
          ),
      ],
    ];
    Widget pane(List<Widget> items) => PaneList(
      primary: false,
      padding: EdgeInsets.fromLTRB(context.inset, 4, context.inset, 20),
      children: items,
    );
    return WeekSwipe(
      sync: sync,
      controller: controller,
      child: context.wide
          ? Row(
              children: [
                Expanded(flex: 59, child: pane(main)),
                const VerticalDivider(width: 1),
                Expanded(flex: 41, child: pane(other)),
              ],
            )
          : pane([...main, ...other]),
    );
  }
}
