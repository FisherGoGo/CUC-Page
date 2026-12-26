import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/courses/domain/course_match.dart';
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
              .where((w) => w.courseId == course.id && w.open(sync.now))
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
        Fact(Icons.place_outlined, lesson.room),
        if (change.isNotEmpty)
          Fact(Icons.swap_horiz_rounded, change, color: context.c.primary),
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
          actionLink(context, '查看课程', () {
            leave();
            onCourse(course.id);
          }, size: 17),
          const Divider(height: 36),
          sectionHeading('相关任务', size: 19),
          if (linked.isEmpty) emptyNote(context, '暂无关联的未关闭任务'),
          for (final w in linked.take(4))
            summaryTile(
              context,
              Icon(Icons.check_box_outlined, color: context.muted),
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
