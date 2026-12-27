import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/features/tasks/application/task_controller.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

Future<String?> chooseTaskCourse(
  BuildContext context,
  CampusData sync,
  String? filterCourse,
) {
  final entries = {
    for (final c in sync.catalog) c.id: c.name,
    for (final item in sync.work)
      if (item.courseId.isNotEmpty) item.courseId: item.course,
  };
  return panel<String>(
    context,
    '按课程筛选',
    Column(
      children: [
        for (final e in {'': '全部课程', ...entries}.entries)
          ListTile(
            selected: (filterCourse ?? '') == e.key,
            title: Text(splitTitle(e.value).$2, semanticsLabel: e.value),
            onTap: () => Navigator.pop(context, e.key),
          ),
      ],
    ),
  );
}

Future<TaskFilter?> chooseTaskFilter(
  BuildContext context,
  TaskFilter filter, {
  required bool remember,
}) {
  var handled = filter.completion, type = filter.type, desc = filter.reverseDue;
  return panel<TaskFilter>(
    context,
    '作业筛选',
    StatefulBuilder(
      builder: (ctx, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('类型'),
          gap,
          Choose(
            [for (final t in TaskType.values) t.label],
            type.index,
            (v) => set(() => type = TaskType.values[v]),
            stretched: true,
          ),
          const SizedBox(height: 16),
          const Text('本机标记'),
          gap,
          Choose(
            [for (final c in Completion.values) c.label],
            handled.index,
            (v) => set(() => handled = Completion.values[v]),
            stretched: true,
          ),
          const SizedBox(height: 16),
          const Text('截止时间'),
          gap,
          Choose(
            const ['从早到晚', '从晚到早'],
            desc ? 1 : 0,
            (v) => set(() => desc = v == 1),
            stretched: true,
          ),
          const SizedBox(height: 16),
          Text(
            remember
                ? '待办来自畅课，未关闭包含仍开放的任务。本机会记住状态、筛选和排序，课程选择仅本次有效。'
                : '本次筛选不会改变「作业」页的偏好。',
            style: style(13, color: ctx.muted),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              TextButton(
                onPressed: () => set(() {
                  type = TaskType.all;
                  handled = Completion.all;
                  desc = false;
                }),
                child: const Text('重置'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => Navigator.pop(
                  ctx,
                  TaskFilter(type: type, completion: handled, reverseDue: desc),
                ),
                child: const Text('应用筛选'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
