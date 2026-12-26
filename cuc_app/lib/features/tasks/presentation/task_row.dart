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
  });
  final CampusData sync;
  final Assignment item;
  final ValueChanged<Assignment> onOpen;
  final bool compact, selected;
  @override
  Widget build(BuildContext context) {
    final w = item;
    final done = sync.handled.contains(w.key);
    final delta = (w.day ?? sync.today) - sync.today;
    final stamp = w.listDeadline(sync.today, grouped: !compact);
    final dense = context.pageWidth < 370;
    final badge = done
        ? '已处理'
        : w.locked
        ? '受限'
        : w.expired(sync.now) && w.closed != true
        ? '已截止'
        : w.kind;
    return Tap(
      onTap: () => onOpen(w),
      onLongPress: () => markTask(context, sync, w),
      fill: selected ? context.tint(fire, .065) : null,
      radius: 8,
      padding: EdgeInsets.only(
        top: context.wide
            ? (compact ? 19 : 14)
            : context.pageWidth < 400
            ? 8
            : 10,
        bottom: context.wide
            ? (compact ? 19 : 14)
            : context.pageWidth < 400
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
                if (w.course.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    compact
                        ? shortTitle(w.course)
                        : !context.wide
                        ? splitTitle(w.course).$2
                        : w.course,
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
                    color: !done && delta == 0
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
