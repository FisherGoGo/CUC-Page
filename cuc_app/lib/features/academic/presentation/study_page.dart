import 'package:cuc_page/features/academic/application/study_controller.dart';
import 'package:cuc_page/features/academic/presentation/academic_progress.dart';
import 'package:cuc_page/features/courses/presentation/courses_view.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:material_ui/material_ui.dart';

class StudyPage extends StatelessWidget {
  const StudyPage({
    super.key,
    required this.sync,
    required this.controller,
    required this.onSearch,
    required this.onTasks,
    required this.onAccount,
  });
  final CampusData sync;
  final StudyController controller;
  final VoidCallback onSearch, onAccount;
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
                const ['学业进度', '本学期课程'],
                controller.courses ? 1 : 0,
                (v) => controller.setCourses(v == 1),
              ),
            ),
          ),
          const Divider(),
          Expanded(
            child: controller.courses
                ? CoursesView(
                    sync: sync,
                    courseId: controller.courseId,
                    onSelect: controller.selectCourse,
                    onSearch: onSearch,
                    onTasks: onTasks,
                    onAccount: onAccount,
                  )
                : sync.audit == null
                ? EmptyPane(
                    sync.busy ? '正在同步学业' : '学业尚未同步',
                    onDetails: onAccount,
                  )
                : AcademicProgress(
                    groups: controller.groupsFor(sync.audit!),
                    sync: sync,
                    key: ObjectKey(sync.audit),
                  ),
          ),
        ],
      ),
    );
  }
}
