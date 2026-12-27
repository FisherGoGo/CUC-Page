import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/courses/domain/course_match.dart';
import 'package:cuc_page/features/courses/presentation/course_files.dart';
import 'package:cuc_page/features/courses/presentation/course_name.dart';
import 'package:cuc_page/features/courses/presentation/learning_panel.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:cuc_page/shared/widgets/pane_list.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

class CourseDetail extends StatelessWidget {
  const CourseDetail({
    super.key,
    required this.sync,
    required this.course,
    required this.onTasks,
    required this.onList,
  });
  final CampusData sync;
  final LmsCourse course;
  final ValueChanged<String> onTasks;
  final VoidCallback onList;

  @override
  Widget build(BuildContext context) {
    final c = course;
    final all = sync.calendar
        .expand((w) => w.items)
        .where((l) => l.resolve(sync.book) == c)
        .toList();
    final next = all
        .where(
          (l) =>
              l.day > sync.today || l.day == sync.today && l.end > sync.minute,
        )
        .firstOrNull;
    final session = next ?? all.lastOrNull;
    final label = next == null
        ? '最近一次'
        : next.day == sync.today && next.start <= sync.minute
        ? '正在上课'
        : '下次课';
    final attendance = c.attendance?.toList()
      ?..sort(
        (a, b) =>
            (b.time ?? DateTime.utc(1)).compareTo(a.time ?? DateTime.utc(1)),
      );
    final grades = c.grading;
    final stats = <String, int>{'已到': 0, '迟到': 0, '缺勤': 0};
    for (final a in attendance ?? const <RollCall>[]) {
      stats[a.status] = (stats[a.status] ?? 0) + 1;
    }
    final detail = actionLink(
      context,
      '课程信息',
      () => showDetails(context, '课程信息', c.name, [
        if (c.teacher.isNotEmpty) Fact(Icons.person_outline, c.teacher),
        if (c.code.isNotEmpty) Fact(Icons.tag, '课程编号  ${c.code}'),
        if (c.term.isNotEmpty) Fact(Icons.calendar_month_outlined, c.term),
        if (all.isNotEmpty) ...[
          const Divider(height: 24),
          Text('学期安排', style: style(17, weight: bold)),
          for (final l in all)
            Fact(
              Icons.event_outlined,
              joined([fullDay(l.day), l.hours, l.room]),
            ),
        ],
      ]),
    );
    Widget cachedNote(DateTime at) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Text(
        '暂未更新，以下为 ${syncStamp(at)} 的记录',
        style: style(13, color: context.muted),
      ),
    );
    Widget attendanceRow(RollCall r, {bool full = false}) => Column(
      children: [
        const Divider(),
        Padding(
          padding: EdgeInsets.symmetric(
            vertical: context.wide || full ? 11 : 7,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  r.time == null
                      ? r.title
                      : joined([
                          fullDay(dayIndex(r.time!)),
                          if (full) clock(r.time!),
                          if (full) r.title,
                        ]),
                  style: style(context.wide ? 16 : 14),
                ),
              ),
              gap,
              if (r.status == '已到') const Icon(Icons.check, size: 18),
              const SizedBox(width: 4),
              Text(
                r.status,
                style: style(15, color: r.status == '缺勤' ? context.red : null),
              ),
            ],
          ),
        ),
      ],
    );
    return PaneList(
      key: ValueKey(c.id),
      padding: EdgeInsets.only(
        top: context.wide ? 26 : 9,
        bottom: 30,
        right: context.wide ? 10 : 0,
      ),
      children: [
        if (!context.wide)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              actionLink(
                context,
                '课程列表',
                onList,
                arrow: false,
                icon: Icons.chevron_left,
                color: context.c.onSurface,
              ),
              detail,
            ],
          ),
        Row(
          children: [
            Expanded(
              child: courseName(context, c.name, context.wide ? 29 : 24),
            ),
            if (context.wide) detail,
          ],
        ),
        const SizedBox(height: 12),
        if (session != null)
          Wrap(
            direction: Axis.horizontal,
            spacing: context.wide ? 32 : 8,
            runSpacing: 4,
            children: [
              for (final info in [
                (
                  Icons.schedule_rounded,
                  '$label  ${dayLabel(session.day, sync.today)}  周${weekName(session.day)}  ${session.hours}',
                ),
                (Icons.place_outlined, session.room),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(info.$1, size: context.wide ? 25 : 22),
                    gap,
                    Flexible(
                      child: Text(
                        info.$2,
                        style: style(context.wide ? 19 : 16),
                      ),
                    ),
                  ],
                ),
            ],
          )
        else if (c.teacher.isNotEmpty)
          Text(c.teacher, style: style(15, color: context.muted)),
        const SizedBox(height: 8),
        actionLink(
          context,
          '本课作业与测验',
          () => onTasks(c.id),
          icon: Icons.assignment_outlined,
          size: context.wide ? 19 : 17,
        ),
        if (c.resources == null)
          Text('资料目录尚未同步，请刷新「本学期课程」。', style: style(13, color: context.muted))
        else if (c.resources!.isNotEmpty)
          Tap(
            onTap: () => showCourseFiles(context, sync, c),
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.folder_outlined,
                  size: context.wide ? 24 : 22,
                  color: context.c.primary,
                ),
                gap,
                Expanded(
                  child: Text(
                    '课程资料',
                    style: style(
                      context.wide ? 19 : 17,
                      weight: semi,
                      color: context.c.primary,
                    ),
                  ),
                ),
                small('${c.resources!.length} 份', context, size: 14),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: context.muted,
                ),
              ],
            ),
          ),
        actionLink(
          context,
          '学习进度',
          () => showLearning(context, sync, c),
          icon: Icons.insights_outlined,
          size: context.wide ? 19 : 17,
        ),
        Divider(height: context.wide ? 28 : 19),
        sectionHeading(
          '考勤',
          size: context.wide ? 26 : 20,
          action: attendance != null && attendance.isNotEmpty
              ? actionLink(
                  context,
                  '全部记录',
                  () => panel<void>(
                    context,
                    '全部考勤记录',
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (c.attendanceCachedAt case final at?) cachedNote(at),
                        for (final r in attendance)
                          attendanceRow(r, full: true),
                      ],
                    ),
                  ),
                )
              : null,
        ),
        if (c.attendanceCachedAt case final at?) cachedNote(at),
        if (attendance == null || attendance.isEmpty)
          emptyNote(context, attendance == null ? '考勤暂不可用' : '暂无考勤记录')
        else ...[
          Padding(
            padding: EdgeInsets.symmetric(vertical: context.wide ? 10 : 7),
            child: Wrap(
              spacing: context.wide ? 48 : 22,
              runSpacing: 5,
              children: [
                for (final s in stats.entries)
                  Text(
                    '${s.key} ${s.value} 次',
                    style: style(context.wide ? 18 : 15),
                  ),
              ],
            ),
          ),
          for (final r in attendance.take(2)) attendanceRow(r),
        ],
        Divider(height: context.wide ? 36 : 19),
        sectionHeading('计分组成', size: context.wide ? 26 : 20),
        gap,
        if (c.gradingCachedAt case final at?) cachedNote(at),
        if (grades == null || grades.isEmpty)
          emptyNote(context, grades == null ? '计分组成暂不可用' : '暂无计分组成')
        else
          for (final g in grades) ...[
            Padding(
              padding: EdgeInsets.symmetric(vertical: context.wide ? 11 : 7),
              child: Row(
                children: [
                  Expanded(
                    child: Text(g.name, style: style(context.wide ? 19 : 16)),
                  ),
                  Text(
                    g.percent == null ? '未公布' : '${credits(g.percent)}%',
                    style: style(context.wide ? 20 : 17, weight: bold),
                  ),
                ],
              ),
            ),
            const Divider(),
          ],
      ],
    );
  }
}
