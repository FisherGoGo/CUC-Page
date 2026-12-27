import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/tasks/application/task_controller.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/presentation/task_detail.dart';
import 'package:cuc_page/features/tasks/presentation/task_filters.dart';
import 'package:cuc_page/features/tasks/presentation/task_row.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:cuc_page/shared/widgets/pane_list.dart';
import 'package:material_ui/material_ui.dart';

class TasksPage extends StatelessWidget {
  const TasksPage({
    super.key,
    required this.sync,
    required this.controller,
    required this.onAccount,
  });
  final CampusData sync;
  final TaskController controller;
  final VoidCallback onAccount;
  @override
  Widget build(BuildContext context) {
    if (sync.tasks == null && sync.book == null) {
      return EmptyPane(sync.busy ? '正在同步作业' : '作业尚未同步', onDetails: onAccount);
    }
    final filterCourse = controller.courseId;
    final status = controller.status;
    final list = controller.visible(sync.work, sync.handled, sync.now);
    final selected = context.wide ? controller.selected(list) : null;
    final grouped = groupByDeadline(list, sync.today);
    final flagged = controller.filter.active;
    Future<void> chooseCourse() async {
      final id = await chooseTaskCourse(context, sync, filterCourse);
      if (context.mounted && id != null) {
        controller.setCourse(id.isEmpty ? null : id);
      }
    }

    Future<void> filters() async {
      final filter = await chooseTaskFilter(
        context,
        controller.filter,
        remember: controller.remembersFilters,
      );
      if (context.mounted && filter != null) controller.apply(filter);
    }

    void open(Assignment item) {
      if (context.wide) {
        controller.select(item);
      } else {
        showTask(context, sync, item);
      }
    }

    final tabs = lineTabs(
      context,
      [for (final state in TaskStatus.values) state.label],
      status.index,
      (i) => controller.setStatus(TaskStatus.values[i]),
      smallTabs:
          (context.wide && context.pageWidth < 1250) || context.pageWidth < 500,
    );
    final course =
        sync.catalog.where((c) => c.id == filterCourse).firstOrNull?.name ??
        sync.work
            .where((w) => w.courseId == filterCourse)
            .firstOrNull
            ?.course ??
        (filterCourse == null ? null : '课程已更新');
    final selector = Tap(
      onTap: chooseCourse,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: small(
              course == null ? '全部课程' : shortTitle(course),
              context,
              size: context.wide ? 16 : 14,
              color: course == null ? context.muted : context.c.primary,
            ),
          ),
          const Icon(Icons.keyboard_arrow_down, size: 19),
          if (!controller.filtered &&
              list.isNotEmpty &&
              MediaQuery.textScalerOf(context).scale(14) <= 17)
            small('${list.length} 项', context, size: context.wide ? 14 : 13),
        ],
      ),
    );
    final funnel = Tool(
      Icons.tune_rounded,
      '作业筛选',
      filters,
      box: 44,
      color: flagged ? context.c.primary : context.muted,
    );
    final stacked = !context.wide || context.pageWidth < 1220;
    final entries = <Widget>[
      if (status == TaskStatus.pending && sync.tasks == null)
        noticeLine(context, '畅课待办尚未同步，点此查看同步状态', onAccount)
      else if (sync.issues[CampusPart.tasks] != null ||
          status != TaskStatus.pending &&
              (sync.tasks == null ||
                  sync.book == null ||
                  sync.issues[CampusPart.courses] != null))
        emptyNote(context, '部分任务尚未同步，当前显示可用记录。'),
      for (final group in grouped.entries) ...[
        if (controller.dueDay == null) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(
              5,
              context.wide ? 23 : 10,
              0,
              context.wide ? 8 : 5,
            ),
            child: Row(
              children: [
                Text(
                  group.key,
                  style: style(context.wide ? 21 : 17, weight: bold),
                ),
                if (['今天', '明天'].contains(group.key)) ...[
                  gap,
                  small(
                    dayName(group.value.first.day!),
                    context,
                    size: context.wide ? 15 : 13,
                  ),
                ],
              ],
            ),
          ),
          const Divider(),
        ],
        for (final w in group.value) ...[
          TaskRow(
            sync: sync,
            item: w,
            onOpen: open,
            selected: selected?.key == w.key,
            showPending: status == TaskStatus.all || status == TaskStatus.open,
          ),
          if (w != group.value.last) const Divider(indent: 44),
        ],
      ],
      if (list.isEmpty && !(status == TaskStatus.pending && sync.tasks == null))
        emptyNote(
          context,
          controller.filtered
              ? '没有符合条件的任务'
              : switch (status) {
                  TaskStatus.pending => '畅课目前没有列出待办',
                  TaskStatus.open => '暂无未关闭的任务',
                  TaskStatus.closed => '暂无已关闭的任务',
                  TaskStatus.all => '暂无任务记录',
                },
        ),
      if (list.isEmpty &&
          status == TaskStatus.pending &&
          !controller.filtered &&
          sync.book != null)
        Align(
          alignment: Alignment.centerLeft,
          child: actionLink(
            context,
            '查看未关闭的任务',
            () => controller.setStatus(TaskStatus.open),
          ),
        ),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 6,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.wide ? 24 : 16),
            child: Column(
              children: [
                Row(
                  children: [
                    if (stacked)
                      Flexible(
                        child: FittedBox(fit: BoxFit.scaleDown, child: tabs),
                      )
                    else
                      tabs,
                    if (!stacked) ...[
                      gap,
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: selector,
                        ),
                      ),
                      funnel,
                    ],
                  ],
                ),
                const Divider(),
                if (stacked)
                  Row(
                    children: [
                      Expanded(child: selector),
                      gap,
                      Tap(
                        onTap: filters,
                        child: small(
                          flagged ? '筛选中' : '按截止时间',
                          context,
                          color: flagged ? context.c.primary : null,
                        ),
                      ),
                      funnel,
                    ],
                  ),
                if (controller.filtered)
                  Row(
                    children: [
                      Expanded(
                        child: small(
                          [
                            if (controller.dueDay case final day?)
                              '${dayName(day)}截止',
                            if (flagged) controller.filter.label,
                            '${list.length} 项',
                          ].join(' · '),
                          context,
                          size: 14,
                        ),
                      ),
                      actionLink(
                        context,
                        '清除筛选',
                        controller.clearFilters,
                        arrow: false,
                        icon: Icons.close,
                        size: 14,
                      ),
                    ],
                  ),
                Expanded(
                  child: PaneList(
                    key: ValueKey((
                      status,
                      filterCourse,
                      controller.dueDay,
                      controller.filter,
                    )),
                    padding: const EdgeInsets.only(bottom: 24),
                    children: entries,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (selected != null) ...[
          const VerticalDivider(width: 1),
          Expanded(
            flex: 4,
            child: PaneList(
              key: ValueKey(selected.key),
              padding: EdgeInsets.fromLTRB(24, 0, 24, 28),
              children: [
                sectionHeading(
                  selected.quiz ? '测验详情' : '作业详情',
                  action: Tool(Icons.close, '关闭', controller.closeDetail),
                ),
                const SizedBox(height: 24),
                TaskDetail(sync: sync, item: selected),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
