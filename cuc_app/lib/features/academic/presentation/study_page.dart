import 'package:cuc_page/features/academic/application/study_controller.dart';
import 'package:cuc_page/features/academic/presentation/academic_progress.dart';
import 'package:cuc_page/features/courses/presentation/bulletins_view.dart';
import 'package:cuc_page/features/courses/presentation/courses_view.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:material_ui/material_ui.dart';

class StudyPage extends StatelessWidget {
  const StudyPage({
    super.key,
    required this.sync,
    required this.controller,
    required this.onTasks,
    required this.onAccount,
  });
  final CampusData sync;
  final StudyController controller;
  final VoidCallback onAccount;
  final ValueChanged<String> onTasks;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: context.inset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: lineTabs(
                context,
                const ['我的课程', '公告', '学分进度'],
                controller.tab.index,
                (v) {
                  final next = StudyTab.values[v];
                  if (next != StudyTab.bulletins) {
                    context.preferences.setStudyProgress(
                      next == StudyTab.progress,
                    );
                  }
                  controller.select(next);
                },
              ),
            ),
          ),
          const Divider(),
          Expanded(
            child: controller.tab == StudyTab.bulletins
                ? BulletinsView(sync)
                : controller.courses
                ? CoursesView(
                    sync: sync,
                    courseId: controller.courseId,
                    onSelect: controller.selectCourse,
                    onTasks: onTasks,
                    onAccount: onAccount,
                  )
                : sync.audit == null
                ? EmptyPane(
                    sync.busy ? '正在同步学分进度' : '学分进度尚未同步',
                    onDetails: onAccount,
                  )
                : AcademicProgress(
                    groups: controller.groupsFor(
                      sync.audit!,
                      initialIncomplete: context.preferences.incompleteOnly,
                    ),
                    sync: sync,
                    key: ObjectKey(sync.audit),
                  ),
          ),
        ],
      ),
    );
  }
}
