import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/exams/presentation/exam_list.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/features/schedule/presentation/calendar_pager.dart';
import 'package:cuc_page/features/schedule/presentation/free_period.dart';
import 'package:cuc_page/features/schedule/presentation/lesson_detail.dart';
import 'package:cuc_page/features/schedule/presentation/week_picker.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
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
    required this.onRooms,
    required this.onExams,
    required this.onCourse,
    required this.onSchedule,
  });
  final CampusData sync;
  final TodayController controller;
  final ValueChanged<Assignment> onTask;
  final VoidCallback onExams;
  final ValueChanged<int> onTasks;
  final RoomShortcut onRooms;
  final ValueChanged<String> onCourse;
  final ValueChanged<int> onSchedule;

  @override
  Widget build(BuildContext context) {
    final selected = controller.activeDay(sync);
    final week = sync.weekAt(selected);
    final pin =
        !context.wide &&
        week != null &&
        MediaQuery.sizeOf(context).height >= 540;
    return CalendarPager(
      day: selected,
      header: pin
          ? Padding(
              padding: EdgeInsets.symmetric(horizontal: context.inset),
              child: WeekStrip(sync: sync, week: week, controller: controller),
            )
          : null,
      available: (day) => sync.weekAt(day) != null,
      onSelect: (day) => controller.selectDay(sync, day),
      page: (day) => _content(context, day, pin),
    );
  }

  Widget _content(BuildContext context, int selected, bool pinned) {
    final wide = context.wide;
    final prefs = context.preferences;
    final processed =
        wide &&
        (selected == sync.today
            ? prefs.homeProcessed
            : controller.processed && selected == controller.activeDay(sync));
    final agenda = DayAgenda(sync, selected, processed: processed);
    final DayAgenda(
      :week,
      :current,
      :following,
      :nextDeadline,
      :due,
      :upcomingWork,
      :later,
    ) = agenda;
    void showLesson(AccountLesson l) =>
        showLessonSheet(context, sync, l, onCourse: onCourse, onTask: onTask);

    final finishedFirst = current && agenda.passed.length >= 2;
    final expanded =
        controller.showFinished && selected == controller.activeDay(sync);
    final deadlinesFirst =
        !wide &&
        current &&
        due.isNotEmpty &&
        agenda.pending.isEmpty &&
        !agenda.events.whereType<ExamEvent>().any(
          (e) => e.exam.end == null || e.exam.end! > agenda.minute,
        );
    final limit = wide ? 6 : 3;
    final allWork =
        controller.showAllWork && selected == controller.activeDay(sync);
    final longDay =
        !wide &&
        !deadlinesFirst &&
        current &&
        agenda.pending.length + agenda.events.whereType<ExamEvent>().length >=
            4;
    final main = <Widget>[
      if (week != null && !pinned)
        WeekStrip(
          sync: sync,
          week: week,
          controller: controller,
          day: selected,
          arrows: wide,
        ),
      if (sync.alerts.isNotEmpty && current)
        noticeLine(
          context,
          '${sync.alerts.length} 项日程变动 · 查看详情',
          () => showChanges(context, sync),
        ),
      if (longDay && nextDeadline != null)
        Tap(
          onTap: () => onTask(nextDeadline),
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Text(
                '${clock(nextDeadline.due!)} 截止',
                style: style(14, weight: semi, color: context.c.primary),
              ),
              gap,
              Expanded(
                child: Text(
                  nextDeadline.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style(15, weight: semi),
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: context.muted),
            ],
          ),
        ),
    ];
    final schedule = <Widget>[
      sectionHeading(
        current ? '今日课表' : '${dayLabel(selected, sync.today)}课表',
        size: wide ? 23 : 18,
        action: current
            ? actionLink(
                context,
                '周课表',
                () => onSchedule(selected),
                icon: Icons.view_week_outlined,
                size: wide ? 16 : 14,
              )
            : actionLink(
                context,
                '回到今天',
                () => controller.selectDay(sync, sync.today),
                arrow: false,
                icon: Icons.today,
                size: wide ? 16 : 14,
              ),
      ),
      const Divider(),
      if (sync.week == null)
        emptyNote(context, '今天的课表尚未同步')
      else if (week == null)
        emptyNote(context, '本周课表尚未更新，可在「课表」中查看上次同步的内容。')
      else if (agenda.pending.isEmpty &&
          agenda.passed.isEmpty &&
          !agenda.events.any((e) => e is ExamEvent))
        emptyNote(context, '当天没有排课'),
      if (finishedFirst)
        Tap(
          onTap: controller.toggleFinished,
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '已结束 ${agenda.passed.length} 节课',
                  style: style(15, color: context.muted),
                ),
              ),
              Text(
                expanded ? '收起' : '展开',
                style: style(14, color: context.c.primary),
              ),
              Icon(
                expanded ? Icons.expand_less : Icons.expand_more,
                color: context.c.primary,
                size: 19,
              ),
            ],
          ),
        ),
      for (final event in agenda.events)
        if (event is! DeadlineEvent &&
            !(finishedFirst &&
                !expanded &&
                event is ClassEvent &&
                agenda.passed.contains(event.lesson)))
          AgendaLine(
            event: event,
            sync: sync,
            agenda: agenda,
            onLesson: showLesson,
            onRooms: onRooms,
          ),
      if (following != null) ...[
        const Divider(),
        summaryTile(
          context,
          Icon(Icons.wb_sunny_outlined, color: context.c.primary),
          '${following.day == selected + 1 ? '明天' : fullDay(following.day)} '
          '${time(following.start)}  ${splitTitle(following.label).$2}',
          following.room,
          () => showLesson(following),
        ),
      ],
    ];

    List<Widget> tasks(Iterable<Assignment> rows) => [
      for (final item in rows) ...[
        TaskRow(sync: sync, item: item, onOpen: onTask, compact: true),
        Divider(indent: wide ? 46 : 38),
      ],
    ];
    Widget heading(String text) => Padding(
      padding: EdgeInsets.only(top: wide ? 26 : 17, bottom: wide ? 6 : 3),
      child: Text(
        text,
        style: style(wide ? 18 : 15, weight: semi, color: context.muted),
      ),
    );
    final deadlines = <Widget>[
      if (!wide) const SizedBox(height: 10),
      sectionHeading(
        current ? '今日截止' : '当天截止',
        size: wide ? 23 : 18,
        action: actionLink(
          context,
          '当天作业',
          () => onTasks(selected),
          size: wide ? 16 : 14,
        ),
      ),
      const Divider(),
      if (sync.tasks == null && sync.book == null)
        emptyNote(context, '畅课任务尚未同步')
      else ...[
        if (due.isEmpty)
          emptyNote(
            context,
            sync.tasks == null ||
                    sync.book == null ||
                    sync.catalog.any((c) => c.homeworks == null)
                ? '作业数据不完整，暂未查到当天截止的任务'
                : '当天没有截止的任务',
          )
        else
          ...tasks(due),
      ],
    ];
    final more = <Widget>[
      if (sync.tasks != null || sync.book != null) ...[
        if (wide) ...[
          const SizedBox(height: 16),
          lineTabs(
            context,
            const ['未处理', '已处理'],
            processed ? 1 : 0,
            (i) => current
                ? prefs.setHomeProcessed(i == 1)
                : controller.setProcessed(i == 1),
            smallTabs: context.pageWidth < 1100,
          ),
          const Divider(),
        ],
        if (upcomingWork.isNotEmpty) ...[
          heading(current ? '接下来' : '当天课程的后续作业与测验'),
          ...tasks(allWork ? upcomingWork : upcomingWork.take(limit)),
          if (upcomingWork.length > limit)
            actionLink(
              context,
              allWork ? '收起' : '再看 ${upcomingWork.length - limit} 项',
              controller.toggleWork,
              arrow: false,
            ),
        ],
        if (wide && upcomingWork.isEmpty)
          emptyNote(context, processed ? '没有已处理的后续任务' : '暂无其他待办'),
      ],
      if (later.isNotEmpty && (wide || later.first.day! - sync.today <= 3)) ...[
        SizedBox(height: wide ? 26 : 12),
        sectionHeading(
          '近期考试',
          size: wide ? 21 : 18,
          action: actionLink(context, '考试安排', onExams),
        ),
        for (final r in later.take(wide ? 2 : 1))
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
      padding: EdgeInsets.fromLTRB(context.inset, 4, context.inset, 24),
      children: items,
    );
    return wide
        ? Row(
            children: [
              Expanded(flex: 55, child: pane([...main, ...schedule])),
              const VerticalDivider(width: 1),
              Expanded(flex: 45, child: pane([...deadlines, ...more])),
            ],
          )
        : pane([
            ...main,
            if (deadlinesFirst) ...deadlines,
            ...schedule,
            if (!deadlinesFirst) ...deadlines,
            ...more,
          ]);
  }
}
