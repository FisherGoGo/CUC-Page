import 'package:cuc_page/features/search/application/campus_search.dart';
import 'package:cuc_page/features/services/presentation/service_icon.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

Future<SearchHit?> searchCampus(BuildContext context, CampusData data) =>
    panel<SearchHit>(
      context,
      '搜索',
      ListenableBuilder(
        listenable: data,
        builder: (_, _) => _SearchPanel(CampusSearch(data)),
      ),
      scrollBody: false,
    );

class _SearchPanel extends StatefulWidget {
  const _SearchPanel(this.index);
  final CampusSearch index;
  @override
  State<_SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<_SearchPanel> {
  final query = TextEditingController();
  final focus = FocusNode();
  var category = SearchCategory.all;
  @override
  void dispose() {
    query.dispose();
    focus.dispose();
    super.dispose();
  }

  IconData iconFor(SearchHit hit) => switch (hit) {
    TaskHit(:final task) =>
      task.quiz ? Icons.quiz_outlined : Icons.assignment_outlined,
    ServiceHit(:final entry) => serviceIcon(entry.service),
    CourseHit() => Icons.menu_book_outlined,
    MaterialHit() => Icons.insert_drive_file_outlined,
    ExamHit() => Icons.event_note_outlined,
    LessonHit() => Icons.calendar_month_outlined,
    GroupHit() => Icons.school_outlined,
  };
  @override
  Widget build(BuildContext context) {
    final result = widget.index.overview(query.text, category: category);
    final matches = result.hits;
    void open(SearchHit hit) => Navigator.pop(context, hit);
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: query,
            focusNode: focus,
            autofocus: true,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: category == SearchCategory.all
                  ? '搜课程、作业、资料或校园服务'
                  : '搜索${category.label}',
              hintMaxLines: 1,
              suffixIcon: query.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '清空搜索',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        setState(query.clear);
                        focus.requestFocus();
                      },
                    ),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (matches.isNotEmpty) open(matches.first);
            },
          ),
          if (box.maxHeight >= 168) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: lineTabs(
                context,
                [for (final c in SearchCategory.values) c.label],
                category.index,
                (i) => setState(() => category = SearchCategory.values[i]),
                smallTabs: true,
              ),
            ),
            const Divider(),
          ],
          Flexible(
            child: matches.isEmpty
                ? SingleChildScrollView(
                    child: emptyNote(
                      context,
                      query.text.trim().isEmpty ? '暂无可搜索的记录' : '没有匹配的结果',
                    ),
                  )
                : ListView.builder(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    key: ValueKey((query.text, category)),
                    shrinkWrap: true,
                    itemCount: matches.length,
                    itemBuilder: (ctx, i) {
                      final hit = matches[i];
                      final tile = summaryTile(
                        ctx,
                        Icon(iconFor(hit), color: ctx.muted),
                        hit.title,
                        hit.subtitle,
                        () => open(hit),
                      );
                      if (hit is! LessonHit || result.hiddenLessons == 0) {
                        return tile;
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          tile,
                          Padding(
                            padding: const EdgeInsets.only(left: 40),
                            child: actionLink(
                              ctx,
                              '另有 ${result.hiddenLessons} 次课',
                              () => setState(
                                () => category = SearchCategory.lessons,
                              ),
                              size: 14,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
