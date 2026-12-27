import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/features/services/domain/labs.dart';
import 'package:cuc_page/features/services/presentation/school_link.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/lookup.dart';
import 'package:material_ui/material_ui.dart';

class LabFinder extends StatefulWidget {
  const LabFinder(this.data, {super.key});
  final CampusData data;
  @override
  State<LabFinder> createState() => _LabFinderState();
}

class _LabFinderState extends State<LabFinder> {
  final text = TextEditingController();
  String keyword = '';
  void search() {
    FocusScope.of(context).unfocus();
    setState(() => keyword = text.text.trim());
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: text,
              maxLength: 60,
              decoration: InputDecoration(
                counterText: '',
                hintText: '搜索实验室名称',
                hintMaxLines: 1,
                suffixIcon: ValueListenableBuilder(
                  valueListenable: text,
                  builder: (context, value, _) => value.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: '清空搜索',
                          onPressed: () {
                            text.clear();
                            search();
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => search(),
            ),
          ),
          gap,
          FilledButton(onPressed: search, child: const Text('查询')),
        ],
      ),
      Row(
        children: [
          Expanded(
            child: Text(
              '可约时段和申请条件以学校页面为准。',
              style: style(13, color: context.muted),
            ),
          ),
          gap,
          SchoolLink(widget.data, SchoolService.labs, '去学校预约'),
        ],
      ),
      const Divider(),
      Expanded(
        child: CampusLookup<LabDirectory>(
          key: ValueKey(keyword),
          data: widget.data,
          label: '正在查询实验室',
          read: () => widget.data.labs(keyword),
          builder: (directory, refresh) =>
              _LabResults(widget.data, directory, keyword, refresh),
        ),
      ),
    ],
  );
}

class _LabResults extends StatefulWidget {
  const _LabResults(this.data, this.initial, this.keyword, this.refresh);
  final CampusData data;
  final LabDirectory initial;
  final String keyword;
  final VoidCallback refresh;
  @override
  State<_LabResults> createState() => _LabResultsState();
}

class _LabResultsState extends State<_LabResults> {
  late LabDirectory directory = widget.initial;
  bool busy = false, available = false;
  String? error;
  Future<void> more() async {
    if (busy || widget.data.busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final next = await widget.data.labs(widget.keyword, previous: directory);
      if (mounted) setState(() => directory = next);
    } catch (e) {
      if (mounted) setState(() => error = lookupMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = directory.items;
    final rooms = all.where((l) => l.available).toList();
    final list = available ? rooms : all;
    return ListView(
      key: ValueKey((available, widget.keyword)),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Choose(
                  ['已加载 ${all.length}', '当日可约 ${rooms.length}'],
                  available ? 1 : 0,
                  (v) => setState(() => available = v == 1),
                ),
              ),
            ),
            Tool(Icons.refresh_rounded, '刷新实验室', busy ? () {} : widget.refresh),
          ],
        ),
        if (list.isEmpty)
          emptyNote(context, available ? '已加载的实验室中暂无当日可约项。' : '没有找到匹配的实验室。'),
        for (final lab in list) ...[
          Tap(
            onTap: () =>
                openSchool(context, widget.data, SchoolService.labs, lab: lab),
            tip: '在学校页面查看详情',
            padding: const EdgeInsets.symmetric(vertical: 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(lab.name, style: style(17, weight: semi)),
                    ),
                    const SizedBox(width: 12),
                    Icon(
                      Icons.open_in_new_rounded,
                      size: 17,
                      color: context.muted,
                    ),
                  ],
                ),
                gap,
                Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    Text(
                      lab.daily,
                      style: style(
                        14,
                        weight: semi,
                        color: lab.available
                            ? context.colorOf(2)
                            : context.muted,
                      ),
                    ),
                    if (lab.address.isNotEmpty)
                      SelectableText(
                        lab.address,
                        style: style(14, color: context.muted),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(),
        ],
        if (busy)
          const LookupLoading('正在加载更多实验室')
        else if (error != null)
          LookupError(error!, retry: widget.refresh)
        else if (directory.more)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: OutlinedButton(
              onPressed: widget.data.busy ? null : more,
              child: const Text('加载更多实验室'),
            ),
          ),
        const SizedBox(height: 18),
      ],
    );
  }
}
