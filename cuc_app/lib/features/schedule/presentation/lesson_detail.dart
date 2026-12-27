import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/courses/domain/course_match.dart';
import 'package:cuc_page/features/courses/presentation/course_files.dart';
import 'package:cuc_page/features/courses/presentation/course_name.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

String lessonChange(CampusData sync, AccountLesson l) =>
    sync.alerts[l.eventKey]?.split('\n').last ?? l.change;
String changeLabel(CampusData sync, AccountLesson lesson) {
  final change = lessonChange(sync, lesson);
  if (change.isEmpty) return '';
  return change.contains('教室') ? '教室变更' : '排课变动';
}

Color lessonColor(BuildContext context, CampusData sync, AccountLesson lesson) {
  final index = sync.catalog.indexOf(
    lesson.resolve(sync.book) ?? const LmsCourse(id: '', name: ''),
  );
  final h = index < 0
      ? lesson.name.runes.fold<int>(0, (n, r) => (n * 31 + r) % 7)
      : index;
  return context.colorOf([3, 4, 1, 0, 5, 2, 6][h % 7]);
}

void showChanges(BuildContext context, CampusData sync) {
  panel<void>(
    context,
    '日程变动',
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final detail in sync.alerts.values) ...[
          Text(detail, style: style(15, height: 1.7)),
          const Divider(height: 24),
        ],
        FilledButton(
          onPressed: () {
            sync.dismissAlerts();
            Navigator.pop(context);
          },
          child: const Text('知道了'),
        ),
      ],
    ),
  );
}

void showLessonSheet(
  BuildContext context,
  CampusData sync,
  AccountLesson lesson, {
  required ValueChanged<String> onCourse,
  required ValueChanged<Assignment> onTask,
}) {
  panel<void>(
    context,
    '课程详情',
    LessonDetail(
      sync: sync,
      lesson: lesson,
      onCourse: onCourse,
      onTask: onTask,
      modal: true,
    ),
  );
}

class LessonDetail extends StatelessWidget {
  const LessonDetail({
    super.key,
    required this.sync,
    required this.lesson,
    required this.onCourse,
    required this.onTask,
    this.modal = false,
  });
  final CampusData sync;
  final AccountLesson lesson;
  final ValueChanged<String> onCourse;
  final ValueChanged<Assignment> onTask;
  final bool modal;

  @override
  Widget build(BuildContext context) {
    final course = lesson.resolve(sync.book);
    final linked = course == null
        ? <Assignment>[]
        : sync.work
              .where(
                (w) =>
                    w.courseId == course.id &&
                    w.open(sync.now) &&
                    !w.expired(sync.now) &&
                    (sync.tasks == null || w.pending) &&
                    !sync.handled.contains(w.key),
              )
              .toList();
    final change = lessonChange(sync, lesson);
    void leave() {
      if (modal) Navigator.pop(context);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        courseName(context, lesson.label, context.wide ? 23 : 21),
        const SizedBox(height: 18),
        Fact(Icons.calendar_today_outlined, fullDay(lesson.day)),
        Fact(Icons.schedule_rounded, lesson.hours),
        Fact(
          Icons.place_outlined,
          lesson.room,
          color: change.isEmpty ? null : context.c.primary,
        ),
        if (change.isNotEmpty)
          Fact(Icons.swap_horiz_rounded, change, color: context.muted),
        if (lesson.teacher.isNotEmpty)
          Fact(Icons.person_outline_rounded, lesson.teacher),
        Fact(
          Icons.view_agenda_outlined,
          lesson.firstPeriod == lesson.lastPeriod
              ? '第 ${lesson.firstPeriod} 节'
              : '第 ${lesson.firstPeriod}–${lesson.lastPeriod} 节',
        ),
        if (sync.alerts.containsKey(lesson.eventKey))
          actionLink(context, '查看日程变动', () => showChanges(context, sync)),
        if (course != null) ...[
          gap,
          Wrap(
            spacing: 18,
            children: [
              actionLink(context, '查看课程', () {
                leave();
                onCourse(course.id);
              }, size: 17),
              if (course.resources?.isNotEmpty == true)
                actionLink(
                  context,
                  '课程资料',
                  () => showCourseFiles(context, sync, course),
                  size: 17,
                ),
            ],
          ),
          const Divider(height: 36),
          sectionHeading(sync.tasks == null ? '相关任务' : '本课待办', size: 19),
          if (linked.isEmpty)
            emptyNote(context, sync.tasks == null ? '畅课待办尚未同步' : '暂无未处理的待办'),
          for (final w in linked.take(4))
            summaryTile(
              context,
              Icon(
                w.quiz ? Icons.quiz_outlined : Icons.assignment_outlined,
                color: context.muted,
              ),
              w.title,
              w.deadline(sync.today),
              () {
                leave();
                onTask(w);
              },
            ),
        ],
      ],
    );
  }
}
