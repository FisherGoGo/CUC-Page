import 'dart:async';

import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/courses/presentation/course_files.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/domain/verified_task.dart';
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
      item.quiz ? '测验详情' : '作业详情',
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

class TaskDetail extends StatefulWidget {
  const TaskDetail({super.key, required this.sync, required this.item});
  final CampusData sync;
  final Assignment item;

  @override
  State<TaskDetail> createState() => _TaskDetailState();
}

class _TaskDetailState extends State<TaskDetail> {
  VerifiedTask? _record;
  SyncIssue? _issue;
  bool _checking = false;
  bool _withhold = false;

  @override
  void didUpdateWidget(TaskDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item != widget.item || oldWidget.sync != widget.sync) {
      _record = null;
      _issue = null;
      _checking = false;
      _withhold = false;
    }
  }

  Future<void> _check() async {
    final item = widget.item, sync = widget.sync;
    setState(() => _checking = true);
    VerifiedTask? record;
    SyncIssue? issue;
    try {
      record = await sync.checkTask(item);
    } on SyncIssue catch (e) {
      issue = e;
    } catch (_) {
      issue = SyncIssue.unavailable;
    }
    if (!mounted || widget.item != item || widget.sync != sync) return;
    setState(() {
      _checking = false;
      _record = record;
      _issue = issue;
      // A timeout on retry must not reveal details we just learned are stale.
      _withhold =
          record == null &&
          (_withhold ||
              issue == SyncIssue.permission ||
              issue == SyncIssue.incomplete);
    });
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.item, sync = widget.sync;
    final record = _record;
    final byGroup = record?.work.byGroup ?? w.group;
    final files = record?.work.files ?? w.files;
    final description = record?.work.description ?? w.description;
    final available = !w.locked && sync.canUseLms && w.activityId != null;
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
        if (record?.starts case final start?)
          Fact(
            Icons.play_circle_outline,
            '${fullDay(dayIndex(start))} ${clock(start)} 开始',
          ),
        if (byGroup == true) const Fact(Icons.groups_outlined, '小组作业'),
        if ((record?.work.closed ?? w.closed) == true)
          const Fact(Icons.lock_outline, '已关闭'),
        if (record != null) ...[
          if (record.count case final n?)
            Fact(Icons.history_rounded, '个人提交 $n 次')
          else
            const Fact(Icons.history_rounded, '畅课未提供个人提交次数'),
          if (record.limit case final n? when n > 0)
            Fact(Icons.repeat_rounded, '最多提交 $n 次'),
          if (byGroup == true)
            Text('小组提交情况请在畅课确认。', style: style(13, color: context.muted)),
        ],
        if (_issue case final issue?)
          Fact(
            Icons.info_outline,
            _withhold ? '无法确认最新待办与访问权限，请刷新畅课后重试。' : issue.label,
          ),
        if (available && w.pending)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: sync.busy || _checking ? null : _check,
              icon: const Icon(Icons.sync_rounded, size: 18),
              label: Text(
                _checking
                    ? '正在核对…'
                    : record == null
                    ? '核对畅课记录'
                    : '重新核对',
              ),
            ),
          ),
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
        else if (_withhold)
          emptyNote(context, '请同步后重新查看。')
        else ...[
          if (description.isNotEmpty)
            SelectableText(
              description,
              style: style(context.wide ? 17 : 16, height: 1.66),
            )
          else if (files.isEmpty &&
              !(record?.work.filesUnavailable ?? w.filesUnavailable))
            Text(
              w.quiz ? '测验要求请在畅课查看。' : '畅课未提供文字说明。',
              style: style(15, color: context.muted),
            ),
          if (files.isNotEmpty) ...[
            if (description.isNotEmpty) const SizedBox(height: 18),
            Text(
              '附件 · ${files.length}',
              style: style(14, weight: semi, color: context.muted),
            ),
            for (final file in files) AttachmentRow(file: file),
          ],
          if (record?.work.filesUnavailable ?? w.filesUnavailable)
            const Fact(Icons.info_outline, '附件目录暂不可用，请在畅课查看。'),
          if (available && !w.quiz) ...[
            const SizedBox(height: 18),
            ActivityLink(
              data: sync,
              courseId: w.courseId,
              activityId: w.activityId!,
              label: '在畅课打开作业',
            ),
          ],
        ],
        const SizedBox(height: 20),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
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
