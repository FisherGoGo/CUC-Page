import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/courses/domain/course_match.dart';
import 'package:cuc_page/features/courses/presentation/course_detail.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:cuc_page/shared/widgets/pane_list.dart';
import 'package:material_ui/material_ui.dart';

class CoursesView extends StatelessWidget {
  const CoursesView({
    super.key,
    required this.sync,
    required this.courseId,
    required this.onSelect,
    required this.onTasks,
    required this.onAccount,
  });
  final CampusData sync;
  final String? courseId;
  final ValueChanged<String?> onSelect;
  final VoidCallback onAccount;
  final ValueChanged<String> onTasks;
  @override
  Widget build(BuildContext context) {
    Widget detail(LmsCourse course) => CourseDetail(
      key: ValueKey(course.id),
      sync: sync,
      course: course,
      onTasks: onTasks,
      onList: () => onSelect(null),
    );
    if (sync.book == null) {
      return EmptyPane(sync.busy ? '正在同步课程' : '课程尚未同步', onDetails: onAccount);
    }
    if (sync.catalog.isEmpty) return const EmptyPane('本学期暂无课程');
    final chosen = sync.catalog.where((c) => c.id == courseId).firstOrNull;
    if (!context.wide && chosen != null) return detail(chosen);
    final next = <LmsCourse, AccountLesson>{};
    final today = sync.today, minute = sync.minute, now = sync.now;
    for (final lesson in sync.calendar.expand((week) => week.items)) {
      if (lesson.day < today || lesson.day == today && lesson.end <= minute) {
        continue;
      }
      final match = lesson.resolve(sync.book);
      if (match != null) next.putIfAbsent(match, () => lesson);
    }
    // The calendar is chronological. Add the remaining courses in the
    // original LMS order so unscheduled courses remain easy to find.
    final ordered = [
      ...next.keys,
      ...sync.catalog.where((c) => !next.containsKey(c)),
    ];
    final active = chosen ?? (context.wide ? ordered.first : null);
    final count = <String, int>{};
    for (final task in sync.work) {
      if (task.pending &&
          task.open(now) &&
          !task.expired(now) &&
          !sync.handled.contains(task.key)) {
        count.update(task.courseId, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    Widget summary(LmsCourse c) {
      final lesson = next[c];
      final pending = count[c.id] ?? 0;
      final info = joined([
        if (lesson != null)
          lesson.day == today && lesson.start <= minute
              ? '正在上课 · ${time(lesson.end)} 下课'
              : '${dayLabel(lesson.day, today)} ${time(lesson.start)}',
        if (lesson != null) lesson.room,
        if (lesson == null && c.teacher.isNotEmpty) c.teacher,
        if (c.resources?.isNotEmpty == true) '${c.resources!.length} 份资料',
      ]);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  splitTitle(c.name).$2,
                  style: style(context.wide ? 19 : 17, weight: semi),
                ),
              ),
              if (pending > 0) ...[
                gap,
                Text(
                  '$pending 项待办',
                  style: style(13, color: context.c.primary, weight: semi),
                ),
              ],
            ],
          ),
          if (info.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              info,
              style: style(14, color: context.muted),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      );
    }

    final list = PaneList(
      padding: EdgeInsets.only(
        top: context.wide ? 10 : 12,
        bottom: context.wide ? 14 : 24,
        right: context.wide ? 14 : 0,
      ),
      children: [
        for (final c in ordered) ...[
          Tap(
            onTap: () => onSelect(c.id),
            radius: 10,
            fill: c == active ? context.c.primaryContainer : null,
            padding: EdgeInsets.symmetric(
              vertical: context.wide ? 16 : 12,
              horizontal: context.wide ? 12 : 5,
            ),
            child: Row(
              children: [
                Expanded(child: summary(c)),
                Icon(
                  Icons.chevron_right_rounded,
                  color: c == active ? context.c.primary : context.muted,
                ),
              ],
            ),
          ),
          if (c != active) const Divider(),
        ],
      ],
    );
    if (!context.wide) return list;
    return Row(
      children: [
        Expanded(flex: 46, child: list),
        const SizedBox(width: 10),
        const VerticalDivider(width: 1),
        const SizedBox(width: 28),
        Expanded(flex: 54, child: detail(active!)),
      ],
    );
  }
}
