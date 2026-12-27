import 'dart:math' as math;

import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/features/academic/application/group_explorer.dart';
import 'package:cuc_page/features/academic/domain/audit_snapshot.dart';
import 'package:cuc_page/features/academic/presentation/academic_overview.dart';
import 'package:cuc_page/features/academic/presentation/group_details.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:cuc_page/shared/widgets/pane_list.dart';
import 'package:material_ui/material_ui.dart';

class AcademicProgress extends StatefulWidget {
  const AcademicProgress({super.key, required this.groups, required this.sync});
  final GroupExplorer groups;
  final CampusData sync;
  @override
  State<AcademicProgress> createState() => _AcademicProgressState();
}

class _AcademicProgressState extends State<AcademicProgress> {
  GroupExplorer get groups => widget.groups;
  AuditSnapshot get data => groups.data;
  bool get incomplete => groups.incomplete;
  void _filterIncomplete(bool value) {
    setState(() => groups.incomplete = value);
    context.preferences.setIncompleteOnly(value);
  }

  bool get searching => groups.searching;
  bool get wide => context.wide;
  double widthForMetrics(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 1100 ? 98 : 128;
  Widget group(int i, int depth) {
    final node = data.nodes[i],
        need = node.requiredCredits,
        earned = node.earnedCredits;
    final gapValue = need != null && earned != null
        ? math.max(0, need - earned)
        : null;
    final completed = node.result == AuditStatus.completed;
    final ratio = !completed && need != null && need > 0 && earned != null
        ? earned / need
        : null;
    final status =
        node.result == AuditStatus.incomplete &&
            gapValue != null &&
            gapValue > 0
        ? '还差 ${credits(gapValue)} 学分'
        : node.status;
    final showCount = need != null || earned != null;
    final metric = showCount
        ? '${credits(earned)} / ${credits(need)}'
        : node.requiredCourses != null
        ? '${credits(node.completedCourses)} / ${credits(node.requiredCourses)} 门'
        : node.requiredGroups != null
        ? '${credits(node.completedGroups)} / ${credits(node.requiredGroups)} 组'
        : '查看要求';
    final drill = !groups.filtered && node.children.isNotEmpty;
    void details() => showGroupDetails(context, widget.sync, data, node);
    final state = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (completed) const Icon(Icons.check_rounded, size: 19),
        Flexible(
          child: Text(
            status,
            style: style(
              wide ? 18 : 14,
              weight: semi,
              color: completed ? context.muted : context.c.primary,
            ),
          ),
        ),
      ],
    );
    final name = Text(node.name, style: style(wide ? 20 : 16, weight: bold));
    final summary = Row(
      children: [
        if (wide)
          SizedBox(
            width: widthForMetrics(context),
            child: Text(metric, style: style(18, color: context.muted)),
          )
        else
          Flexible(
            flex: 3,
            child: Text(metric, style: style(14, color: context.muted)),
          ),
        gap,
        if (ratio != null)
          Expanded(child: creditBar(context, ratio, wide ? 9 : 6)),
      ],
    );
    return Padding(
      padding: EdgeInsets.only(
        left: ((groups.filtered) ? 0 : depth.clamp(0, 3)) * 12.0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Tap(
              onTap: drill ? () => setState(() => groups.toggle(i)) : details,
              padding: EdgeInsets.symmetric(vertical: wide ? 20 : 10),
              child: Row(
                children: [
                  if (drill)
                    Icon(
                      groups.expanded(i)
                          ? Icons.keyboard_arrow_down
                          : Icons.chevron_right,
                      size: 19,
                    ),
                  if (drill)
                    const SizedBox(width: 5)
                  else
                    const SizedBox(width: 24),
                  if (wide) ...[
                    Expanded(flex: 3, child: name),
                    gap,
                    Expanded(flex: 5, child: summary),
                    SizedBox(
                      width: 160,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: state,
                      ),
                    ),
                  ] else
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: name),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: state,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          summary,
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          Tool(
            drill ? Icons.info_outline : Icons.chevron_right,
            '查看${node.name}要求',
            details,
            box: wide ? 44 : 34,
            size: 20,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = groups.visible();
    return PaneList(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        AcademicOverview(data),
        Row(
          children: [
            Expanded(
              child: Text('课程组', style: style(wide ? 24 : 19, weight: bold)),
            ),
            Tool(
              searching ? Icons.close : Icons.search,
              searching ? '关闭检索' : '搜索课程组',
              () => setState(groups.toggleSearch),
            ),
            const SizedBox(height: 20, child: VerticalDivider(width: 20)),
            Tap(
              onTap: () => _filterIncomplete(!incomplete),
              child: small('仅未达标', context, size: wide ? 16 : 13),
            ),
            Switch.adaptive(
              inactiveTrackColor: context.c.outlineVariant,
              value: incomplete,
              onChanged: _filterIncomplete,
            ),
          ],
        ),
        if (searching)
          TextFormField(
            initialValue: groups.searchText,
            autofocus: groups.searchText.isEmpty,
            decoration: const InputDecoration(hintText: '组名、编号或修读规则'),
            onChanged: (v) => setState(() => groups.searchText = v),
          ),
        if (items.isEmpty)
          emptyNote(context, groups.filtered ? '没有匹配的课程组' : '未提供课程组'),
        for (final (i, depth) in items) ...[group(i, depth), const Divider()],
      ],
    );
  }
}
