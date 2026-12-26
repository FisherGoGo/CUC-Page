import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/features/academic/domain/audit_snapshot.dart';
import 'package:cuc_page/features/academic/domain/group_courses.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

void showGroupDetails(
  BuildContext context,
  CampusData sync,
  AuditSnapshot data,
  AuditNode n,
) {
  final rule = n.rule;
  final list = <GroupCourse>[];
  int page = 1;
  bool loading = false, more = true;
  String? error;
  panel<void>(
    context,
    '课程组要求',
    StatefulBuilder(
      builder: (ctx, set) {
        Future<void> read() async {
          if (loading) return;
          set(() {
            loading = true;
            error = null;
          });
          try {
            final result = await sync.group(data, n, page);
            if (!ctx.mounted) return;
            list.addAll(result.courses);
            more = result.hasNextPage(list.length);
            page++;
          } catch (e) {
            error = e is SyncIssue ? e.label : '暂时无法读取组内课程';
          }
          if (ctx.mounted) set(() => loading = false);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(n.name, style: style(21, weight: bold)),
            gap,
            Text(
              joined([n.type ?? '', n.status]),
              style: style(15, color: ctx.muted),
            ),
            if (n.requiredCredits != null || n.earnedCredits != null)
              Fact(
                Icons.school_outlined,
                '已获 ${credits(n.earnedCredits)} / 要求 ${credits(n.requiredCredits)} 学分',
              ),
            if (n.requiredCourses != null || n.completedCourses != null)
              Fact(
                Icons.menu_book,
                '已修 ${credits(n.completedCourses)} / 要求 ${credits(n.requiredCourses)} 门',
              ),
            if (n.requiredGroups != null || n.completedGroups != null)
              Fact(
                Icons.view_list_outlined,
                '已完成 ${credits(n.completedGroups)} / 要求 ${credits(n.requiredGroups)} 个子组',
              ),
            if (rule != null) ...[
              if (rule.type != null) emptyNote(ctx, rule.type!),
              if (rule.description != null)
                SelectableText(rule.description!, style: style(15)),
              for (final pair in [
                ('至少修读门数', rule.minimumCourses),
                ('最低学分', rule.minimumCredits),
                ('最高学分', rule.maximumCredits),
                ('至少完成子组数', rule.minimumGroups),
              ])
                if (pair.$2 != null)
                  Fact(Icons.rule, '${pair.$1}  ${credits(pair.$2)}'),
            ],
            for (final i in n.children)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(data.nodes[i].name),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showGroupDetails(ctx, sync, data, data.nodes[i]),
              ),
            if (n.hasIssues) emptyNote(ctx, '部分要求需要在教务核对'),
            if (n.code != null)
              SelectableText(
                '组号  ${n.code}',
                style: style(12, color: ctx.muted),
              ),
            if (n.code != null && sync.canQueryGroups) ...[
              const Divider(height: 22),
              for (final item in list)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(item.title),
                  subtitle: Text(
                    joined([
                      item.code,
                      item.term,
                      if (item.credits.isNotEmpty) '${item.credits} 学分',
                    ]),
                  ),
                  trailing: Text(item.status),
                ),
              if (!more && list.isEmpty) emptyNote(ctx, '教务未返回组内课程'),
              if (error != null) emptyNote(ctx, error!),
              if (more)
                TextButton(
                  onPressed: loading ? null : read,
                  child: Text(
                    loading
                        ? '查询中…'
                        : page == 1
                        ? '查询组内课程'
                        : '加载更多课程',
                  ),
                ),
            ],
          ],
        );
      },
    ),
  );
}
