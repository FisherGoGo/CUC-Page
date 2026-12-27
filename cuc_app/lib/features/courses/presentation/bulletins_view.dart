import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/courses/domain/course_updates.dart';
import 'package:cuc_page/features/courses/presentation/course_files.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:cuc_page/shared/widgets/lookup.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

class BulletinsView extends StatefulWidget {
  const BulletinsView(this.data, {super.key});
  final CampusData data;
  @override
  State<BulletinsView> createState() => _BulletinsViewState();
}

class _BulletinsViewState extends State<BulletinsView> {
  bool platform = false;
  int page = 1;
  int refresh = 0;
  String stamp(Bulletin item) {
    final day = dayIndex(item.published);
    final when = item.published.year == widget.data.now.year
        ? dayLabel(day, widget.data.today)
        : '${item.published.year}/${compactDay(day)}';
    return '$when  ${clock(item.published)}';
  }

  String source(Bulletin item) => platform ? '畅课平台' : shortTitle(item.course);

  void detail(Bulletin item) {
    panel<void>(
      context,
      source(item),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectableText(item.title, style: style(21, weight: bold)),
          const SizedBox(height: 8),
          Text(stamp(item), style: style(14, color: context.muted)),
          const SizedBox(height: 18),
          if (item.body.isNotEmpty)
            SelectableText(item.body, style: style(16, height: 1.55))
          else if (item.files.isEmpty)
            emptyNote(context, '公告未提供文字内容。'),
          if (item.files.isNotEmpty) ...[
            const Divider(height: 30),
            Text('附件  ${item.files.length}', style: style(16, weight: semi)),
            for (final file in item.files) AttachmentRow(file: file),
          ],
          if (item.files.isNotEmpty || item.body.contains('[链接]'))
            emptyNote(context, '请在畅课公告原文中查看链接或下载附件。'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Choose(const ['本学期课程公告', '平台公告'], platform ? 1 : 0, (v) {
                if (platform != (v == 1)) {
                  setState(() {
                    platform = v == 1;
                    page = 1;
                  });
                }
              }),
            ),
          ),
          Tool(
            Icons.refresh_rounded,
            '刷新公告',
            () => setState(() {
              refresh++;
              page = 1;
            }),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Expanded(
        child: CampusLookup<BulletinPage>(
          key: ValueKey((platform, page, refresh)),
          data: widget.data,
          read: () => widget.data.bulletins(platform: platform, page: page),
          label: platform ? '正在查询平台公告' : '正在查询课程公告',
          builder: (data, _) => ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              if (data.items.isEmpty)
                emptyNote(
                  context,
                  data.pages > 1
                      ? '本页没有可见公告。'
                      : platform
                      ? '暂无平台公告。'
                      : '本学期暂无可见的课程公告。',
                ),
              for (final item in data.items) ...[
                Tap(
                  onTap: () => detail(item),
                  padding: const EdgeInsets.symmetric(
                    vertical: 17,
                    horizontal: 2,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              source(item),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: style(
                                14,
                                color: context.c.primary,
                                weight: semi,
                              ),
                            ),
                          ),
                          gap,
                          Text(
                            stamp(item),
                            style: style(13, color: context.muted),
                          ),
                        ],
                      ),
                      gap,
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: style(context.wide ? 20 : 17, weight: bold),
                      ),
                      if (item.body.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          item.body.replaceAll(RegExp(r'\s+'), ' '),
                          style: style(15, color: context.muted, height: 1.45),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      if (item.files.isNotEmpty) ...[
                        gap,
                        small('${item.files.length} 个附件', context, size: 13),
                      ],
                    ],
                  ),
                ),
                const Divider(),
              ],
              if (data.pages > 1)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: page == 1
                          ? null
                          : () => setState(() => page--),
                      child: const Text('上一页'),
                    ),
                    Text(
                      '$page / ${data.pages}',
                      style: style(14, color: context.muted),
                    ),
                    TextButton(
                      onPressed: page == data.pages
                          ? null
                          : () => setState(() => page++),
                      child: const Text('下一页'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    ],
  );
}
