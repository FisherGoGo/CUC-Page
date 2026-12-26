import 'dart:async';

import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

void markTask(BuildContext context, CampusData sync, Assignment item) {
  final done = sync.handled.contains(item.key);
  unawaited(sync.mark(item.key));
  notice(
    context,
    done ? '已恢复为未处理' : '已在本机标记为已处理',
    undo: () {
      if (sync.work.contains(item) && sync.handled.contains(item.key) != done) {
        unawaited(sync.mark(item.key));
      }
    },
  );
}

Future<void> showTask(BuildContext context, CampusData sync, Assignment item) =>
    panel<void>(
      context,
      '任务详情',
      ListenableBuilder(
        listenable: sync,
        builder: (ctx, _) {
          final latest = sync.work.where((w) => w.key == item.key).firstOrNull;
          return latest == null
              ? emptyNote(ctx, '这项任务已更新，请返回列表查看')
              : TaskDetail(sync: sync, item: latest);
        },
      ),
    );

class TaskDetail extends StatelessWidget {
  const TaskDetail({super.key, required this.sync, required this.item});
  final CampusData sync;
  final Assignment item;

  @override
  Widget build(BuildContext context) {
    final w = item;
    final done = sync.handled.contains(w.key);
    final d = w.due;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(w.title, style: style(context.wide ? 29 : 23, weight: bold)),
        gap,
        Text(
          w.course,
          style: style(context.wide ? 17 : 15, color: context.muted),
        ),
        const SizedBox(height: 18),
        Fact(
          Icons.schedule_rounded,
          d == null ? '截止时间待定' : '${w.deadline(sync.today)} 截止',
          color: context.c.primary,
        ),
        if (d != null)
          Fact(Icons.calendar_today_outlined, '${d.year}年${fullDay(w.day!)}'),
        if (w.group == true) const Fact(Icons.groups_outlined, '小组作业'),
        if (w.closed == true) const Fact(Icons.lock_outline, '已关闭'),
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 24),
        Text(
          w.quiz ? '测验安排' : '作业要求',
          style: style(context.wide ? 22 : 20, weight: bold),
        ),
        const SizedBox(height: 12),
        if (w.locked)
          const Fact(Icons.lock_outline_rounded, '任务受限，仅显示安排')
        else if (w.description.isEmpty)
          emptyNote(context, '请在畅课查看详细要求。')
        else
          SelectableText(
            w.description,
            style: style(context.wide ? 17 : 16, height: 1.66),
          ),
        const SizedBox(height: 28),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: () => markTask(context, sync, w),
          icon: Icon(done ? Icons.undo_rounded : Icons.check_rounded),
          label: Text(
            done ? '撤销已处理' : '标记为已处理',
            style: style(16, weight: semi),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '仅在本机记录，${w.kind}仍需在畅课提交。',
          style: style(13, color: context.muted),
        ),
      ],
    );
  }
}
