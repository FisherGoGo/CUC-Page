import 'package:cuc_page/features/search/application/campus_search.dart';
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
  @override
  void dispose() {
    query.dispose();
    focus.dispose();
    super.dispose();
  }

  IconData iconFor(SearchHit hit) => switch (hit) {
    TaskHit() => Icons.check_box_outlined,
    CourseHit() => Icons.menu_book_outlined,
    ExamHit() => Icons.event_note_outlined,
    LessonHit() => Icons.calendar_month_outlined,
    GroupHit() => Icons.school_outlined,
  };
  @override
  Widget build(BuildContext context) {
    final matches = widget.index.find(query.text);
    void open(SearchHit hit) => Navigator.pop(context, hit);
    return Column(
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
            hintText: '课程、任务、考试或课程组',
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
        gap,
        if (matches.isEmpty)
          emptyNote(context, query.text.trim().isEmpty ? '暂无可搜索的记录' : '没有匹配的结果')
        else
          Flexible(
            child: ListView.builder(
              key: ValueKey(query.text),
              shrinkWrap: true,
              itemCount: matches.length,
              itemBuilder: (ctx, i) {
                final hit = matches[i];
                return summaryTile(
                  ctx,
                  Icon(iconFor(hit), color: ctx.muted),
                  hit.title,
                  hit.subtitle,
                  () => open(hit),
                );
              },
            ),
          ),
      ],
    );
  }
}
