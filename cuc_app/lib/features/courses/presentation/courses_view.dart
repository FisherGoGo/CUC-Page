import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/courses/presentation/course_detail.dart';
import 'package:cuc_page/features/courses/presentation/course_name.dart';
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
    required this.onSearch,
    required this.onTasks,
    required this.onAccount,
  });
  final CampusData sync;
  final String? courseId;
  final ValueChanged<String?> onSelect;
  final VoidCallback onSearch, onAccount;
  final ValueChanged<String> onTasks;
  @override
  Widget build(BuildContext context) {
    Widget detail(LmsCourse course) => CourseDetail(
      sync: sync,
      course: course,
      onTasks: onTasks,
      onList: () => onSelect(null),
    );
    if (sync.book == null) {
      return EmptyPane(sync.busy ? '正在同步课程' : '课程尚未同步', onDetails: onAccount);
    }
    if (sync.catalog.isEmpty) return const EmptyPane('本学期暂无课程');
    final active =
        sync.catalog.where((c) => c.id == courseId).firstOrNull ??
        (context.wide ? sync.catalog.first : null);
    final title = sectionHeading(
      '我的课程',
      size: context.wide ? 27 : 19,
      action: Tool(Icons.search, '查找课程', onSearch),
    );
    final list = PaneList(
      padding: EdgeInsets.only(
        top: context.wide ? 10 : 12,
        bottom: context.wide ? 14 : 24,
        right: context.wide ? 14 : 0,
      ),
      children: [
        if (!context.wide) ...[title, const SizedBox(height: 12)],
        for (final c in sync.catalog) ...[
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
                Expanded(
                  child: courseName(context, c.name, context.wide ? 23 : 17),
                ),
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
    if (!context.wide) return active == null ? list : detail(active);
    return Row(
      children: [
        Expanded(
          flex: 46,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 18, 14, 14),
                child: title,
              ),
              Expanded(child: list),
            ],
          ),
        ),
        const SizedBox(width: 10),
        const VerticalDivider(width: 1),
        const SizedBox(width: 28),
        Expanded(flex: 54, child: detail(active!)),
      ],
    );
  }
}
