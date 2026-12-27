import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/courses/domain/course_updates.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/lookup.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

void showLearning(BuildContext context, CampusData data, LmsCourse course) {
  panel<void>(
    context,
    '畅课学习进度',
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(shortTitle(course.name), style: style(20, weight: bold)),
        const SizedBox(height: 12),
        CampusLookup<LearningProgress>(
          data: data,
          read: () => data.learning(course),
          label: '正在查询学习进度',
          builder: (progress, refresh) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${credits(progress.percent)}%',
                      style: style(30, color: context.c.primary, weight: bold),
                    ),
                  ),
                  Tool(Icons.refresh_rounded, '刷新学习进度', refresh),
                ],
              ),
              gap,
              LinearProgressIndicator(
                value: progress.percent / 100,
                minHeight: 6,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 22),
              if (progress.activities.isNotEmpty)
                Text('已完成活动', style: style(16, weight: bold)),
              for (final item in progress.activities) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  child: Row(
                    children: [
                      Expanded(child: Text(item.type.label, style: style(16))),
                      Text(
                        '已完成 ${item.completed} 项',
                        style: style(15, weight: semi),
                      ),
                      if (item.total > 0) ...[
                        gap,
                        Text(
                          '要求 ${item.total} 项',
                          style: style(14, color: context.muted),
                        ),
                      ],
                    ],
                  ),
                ),
                const Divider(),
              ],
              emptyNote(context, '进度由畅课统计。提交结果和正式成绩请在学校页面核对。'),
            ],
          ),
        ),
      ],
    ),
  );
}
