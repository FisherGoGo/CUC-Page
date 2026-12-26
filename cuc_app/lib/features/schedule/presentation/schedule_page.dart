import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';
import 'package:cuc_page/features/exams/presentation/exam_list.dart';
import 'package:cuc_page/features/schedule/application/schedule_controller.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/features/schedule/presentation/lesson_block.dart';
import 'package:cuc_page/features/schedule/presentation/lesson_detail.dart';
import 'package:cuc_page/features/schedule/presentation/week_grid.dart';
import 'package:cuc_page/features/schedule/presentation/week_picker.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/presentation/task_row.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:cuc_page/shared/widgets/pane_list.dart';
import 'package:material_ui/material_ui.dart';

class SchedulePage extends StatelessWidget {
  const SchedulePage({
    super.key,
    required this.sync,
    required this.controller,
    required this.onAccount,
    required this.onCourse,
    required this.onTask,
  });
  final CampusData sync;
  final ScheduleController controller;
  final VoidCallback onAccount;
  final ValueChanged<String> onCourse;
  final ValueChanged<Assignment> onTask;
  int get day => controller.activeDay(sync);
  void _openLesson(BuildContext context, AccountLesson lesson) {
    if (context.showLessonPane) {
      controller.selectLesson(sync, lesson);
    } else {
      showLessonSheet(
        context,
        sync,
        lesson,
        onCourse: onCourse,
        onTask: onTask,
      );
    }
  }

  Widget _weekBar(BuildContext context, AccountWeek w) {
    final left = sync.weekAt(w.first - 7) != null;
    final right = sync.weekAt(w.first + 7) != null;
    final current = sync.weekAt(sync.today);
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tool(
          Icons.chevron_left_rounded,
          '上一周',
          left ? () => controller.shift(sync, -7) : null,
          size: 25,
        ),
        Tap(
          onTap: () => chooseWeek(context, sync, controller),
          tip: '跳转到教学周',
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Text(
                '第${w.week}周',
                style: style(context.wide ? 19 : 17, weight: bold),
              ),
              const Icon(Icons.keyboard_arrow_down, size: 19),
            ],
          ),
        ),
        Tool(
          Icons.chevron_right_rounded,
          '下一周',
          right ? () => controller.shift(sync, 7) : null,
          size: 25,
        ),
      ],
    );
    final reset = actionLink(
      context,
      '回到本周',
      () => controller.selectDay(sync, sync.today),
      arrow: false,
      size: context.wide ? 16 : 14,
    );
    if (!context.wide) {
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          controls,
          if (current != null) reset else small('缓存', context),
        ],
      );
    }
    return Row(
      children: [
        controls,
        if (context.wide && context.pageWidth > 1110) ...[
          gap,
          Expanded(
            child: small(
              '${dayName(w.first)} – ${dayName(w.first + 6)}',
              context,
              size: 15,
            ),
          ),
        ] else
          const Spacer(),
        if (current == null) small('缓存', context),
        if (context.wide && context.pageWidth >= 1160)
          Tool(
            Icons.view_week_outlined,
            controller.showWeekend ? '收起周末' : '显示周末',
            controller.toggleWeekend,
            color: controller.showWeekend ? context.c.primary : null,
          ),
        if (current != null) reset,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget missing(String part) =>
        EmptyPane(sync.busy ? '正在同步$part' : '$part尚未同步', onDetails: onAccount);
    final w = sync.weekAt(day) ?? sync.week;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: context.inset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!context.wide) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: ScheduleTabs(controller),
            ),
            const Divider(),
          ],
          Expanded(
            child: controller.exams
                ? sync.exams == null
                      ? missing('考试')
                      : ExamList(sync.exams!)
                : w == null
                ? missing('课表')
                : WeekSwipe(
                    sync: sync,
                    controller: controller,
                    child: context.wide
                        ? _desktopWeek(context, w)
                        : _dayList(context, w),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _dayList(BuildContext context, AccountWeek w) {
    final lessons = w.items.where((l) => l.day == day).toList();
    final tasks = sync.work
        .where((t) => t.day == day && t.open(sync.now))
        .toList();
    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        SizedBox(height: context.pageWidth < 400 ? 4 : 10),
        _weekBar(context, w),
        WeekStrip(sync: sync, week: w, controller: controller),
        SizedBox(height: context.pageWidth < 400 ? 5 : 12),
        const Divider(),
        const SizedBox(height: 10),
        for (final r in (sync.exams?.scheduled ?? const <ExamEntry>[]).where(
          (r) => r.day == day,
        ))
          examTile(context, r),
        if (lessons.isEmpty) emptyNote(context, '当天没有排课'),
        for (final (i, l) in lessons.indexed) ...[
          if (i > 0 && l.start - lessons[i - 1].end >= 40)
            Padding(
              padding: EdgeInsets.only(
                left: 68,
                top: context.pageWidth < 400 ? 14 : 22,
                bottom: context.pageWidth < 400 ? 14 : 22,
              ),
              child: Row(
                children: [
                  const Expanded(child: Divider()),
                  gap,
                  Flexible(
                    flex: 8,
                    child: Text(
                      '空档  ${duration(l.start - lessons[i - 1].end)}',
                      textAlign: TextAlign.center,
                      style: style(14, color: context.muted),
                    ),
                  ),
                  gap,
                  const Expanded(child: Divider()),
                ],
              ),
            )
          else
            gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: context.pageWidth >= 400 ? 72 : 64,
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          time(l.start),
                          style: style(17, weight: bold),
                        ),
                      ),
                      gap,
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: small(time(l.end), context, size: 14),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: LessonBlock(
                  sync: sync,
                  lesson: l,
                  onOpen: (lesson) => _openLesson(context, lesson),
                  phone: true,
                ),
              ),
            ],
          ),
        ],
        if (tasks.isNotEmpty) ...[
          SizedBox(height: context.pageWidth < 400 ? 15 : 26),
          const Divider(),
          SizedBox(height: context.pageWidth < 400 ? 9 : 16),
          sectionHeading('当天截止', size: 18),
          for (final t in tasks)
            TaskRow(sync: sync, item: t, onOpen: onTask, compact: true),
        ],
      ],
    );
  }

  Widget _desktopWeek(BuildContext context, AccountWeek w) {
    final selection = controller.selected(sync, w);
    final tests = (sync.exams?.scheduled ?? const <ExamEntry>[]).where((r) {
      final d = r.day;
      return d != null && d >= w.first && d < w.first + 7;
    }).toList();
    final weekend =
        controller.showWeekend ||
        day >= w.first + 5 ||
        w.items.any((l) => l.day >= w.first + 5) ||
        tests.any((r) => r.day! >= w.first + 5);
    final occupied = <(int, int)>{};
    final grid = w.items.every(
      (l) =>
          l.firstPeriod.isOdd &&
          l.lastPeriod.isEven &&
          [
            for (var n = l.firstPeriod; n <= l.lastPeriod; n++)
              occupied.add((l.day, n)),
          ].every((v) => v),
    );
    final detail = context.showLessonPane && selection != null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Column(
            children: [
              _weekBar(context, w),
              const SizedBox(height: 12),
              for (final r in tests.take(2))
                noticeLine(
                  context,
                  '${dayName(r.day!)} 考试 · ${r.title}  ${r.timeLabel}',
                  () => showExam(context, r),
                ),
              Expanded(
                child: !grid
                    ? PaneList(
                        children: [
                          emptyNote(context, '本周有单节或重叠课程，已按时间列出全部安排。'),
                          for (final l in w.items)
                            summaryTile(
                              context,
                              Icon(
                                Icons.calendar_today_outlined,
                                color: lessonColor(context, sync, l),
                              ),
                              l.label,
                              joined([fullDay(l.day), l.hours, l.room]),
                              () => _openLesson(context, l),
                            ),
                        ],
                      )
                    : w.items.isEmpty
                    ? const EmptyPane('这一周没有排课')
                    : WeekGrid(
                        sync: sync,
                        week: w,
                        controller: controller,
                        days: weekend ? 7 : 5,
                        selected: selection,
                        onOpen: (lesson) => _openLesson(context, lesson),
                      ),
              ),
            ],
          ),
        ),
        if (detail) ...[
          const SizedBox(width: 20),
          const VerticalDivider(width: 1),
          SizedBox(
            width: (context.pageWidth * .218).clamp(240, 360),
            child: PaneList(
              padding: const EdgeInsets.only(left: 22, bottom: 24),
              children: [
                sectionHeading(
                  '课程详情',
                  action: Tool(Icons.close, '关闭', controller.closeLesson),
                ),
                const SizedBox(height: 26),
                LessonDetail(
                  sync: sync,
                  lesson: selection,
                  onCourse: onCourse,
                  onTask: onTask,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
