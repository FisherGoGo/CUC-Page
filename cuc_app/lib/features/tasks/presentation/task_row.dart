import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/presentation/deadline.dart';
import 'package:cuc_page/features/tasks/presentation/task_detail.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:material_ui/material_ui.dart';

class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.sync,
    required this.item,
    required this.onOpen,
    this.compact = false,
    this.selected = false,
    this.showPending = false,
  });
  final CampusData sync;
  final Assignment item;
  final ValueChanged<Assignment> onOpen;
  final bool compact, selected, showPending;
  @override
  Widget build(BuildContext context) {
    final w = item;
    final done = sync.handled.contains(w.key);
    final delta = (w.day ?? sync.today) - sync.today;
    final stamp = w.listDeadline(sync.today, grouped: !compact);
    final dense = context.pageWidth < 370;
    final badge = w.closed == true && compact
        ? '已关闭'
        : done
        ? '已处理'
        : w.locked
        ? '受限'
        : w.expired(sync.now) && w.closed != true
        ? '已截止'
        : compact && sync.tasks != null && !w.pending
        ? '未列入待办'
        : showPending && w.pending
        ? '待办 · ${w.kind}'
        : w.kind;
    return Tap(
      onTap: () => onOpen(w),
      onLongPress: () => markTask(context, sync, w),
      fill: selected ? context.tint(fire, .065) : null,
      radius: 8,
      padding: EdgeInsets.only(
        top: context.wide
            ? 14
            : compact
            ? 6
            : dense
            ? 8
            : 10,
        bottom: context.wide
            ? 14
            : compact
            ? 6
            : dense
            ? 8
            : 10,
        right: context.wide ? 10 : 1,
        left: context.wide && !compact ? 14 : 0,
      ),
      child: Row(
        children: [
          Tool(
            done ? Icons.check_box_rounded : Icons.radio_button_unchecked,
            done ? '撤销已处理' : '标记为已处理',
            () => markTask(context, sync, w),
            size: context.wide ? 31 : 27,
            box: dense
                ? 38
                : context.wide && !compact
                ? 56
                : 46,
            color: context.c.outline,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  w.title,
                  style: style(
                    context.wide ? 19 : 16,
                    weight: bold,
                    color: done ? context.muted : null,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (w.course.isNotEmpty || w.files.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (w.files.isNotEmpty) ...[
                        Icon(
                          Icons.attach_file_rounded,
                          semanticLabel: '${w.files.length} 个附件',
                          size: context.wide ? 16 : 14,
                          color: context.muted,
                        ),
                        const SizedBox(width: 3),
                      ],
                      Flexible(
                        child: Text(
                          compact
                              ? shortTitle(w.course)
                              : splitTitle(w.course).$2,
                          semanticsLabel: w.course,
                          style: style(
                            context.wide
                                ? compact
                                      ? 15
                                      : 16
                                : dense
                                ? 12
                                : 13,
                            color: context.muted,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          gap,
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: context.pageWidth >= 1180
                  ? (compact ? 148 : 178)
                  : context.wide
                  ? 124
                  : 118,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  stamp,
                  semanticsLabel: w.spokenDeadline,
                  textAlign: TextAlign.end,
                  style: style(
                    context.wide
                        ? compact
                              ? 16
                              : 18
                        : dense
                        ? 12
                        : 14,
                    color:
                        !done &&
                            delta == 0 &&
                            w.closed != true &&
                            !w.expired(sync.now) &&
                            (sync.tasks == null || w.pending)
                        ? context.c.primary
                        : context.muted,
                    weight: semi,
                  ),
                ),
                if (!compact && done)
                  small(w.kind, context, size: context.wide ? 15 : 12),
                if (!compact || badge != w.kind)
                  small(badge, context, size: context.wide ? 15 : 12),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
