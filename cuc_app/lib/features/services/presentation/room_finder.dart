import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/services/application/services_controller.dart';
import 'package:cuc_page/features/services/domain/classrooms.dart';
import 'package:cuc_page/features/services/presentation/school_link.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/lookup.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

class RoomFinder extends StatefulWidget {
  const RoomFinder(
    this.data, {
    super.key,
    required this.selection,
    this.automatic = true,
  });
  final CampusData data;
  final RoomSelection selection;
  final bool automatic;
  @override
  State<RoomFinder> createState() => _RoomFinderState();
}

class _RoomFinderState extends State<RoomFinder> {
  late int day = widget.selection.day ?? widget.data.today;
  late bool requested = widget.automatic;
  void choose(int next) {
    if (next < widget.data.today) return;
    setState(() {
      day = widget.selection.day = next;
      requested = true;
    });
  }

  Future<void> calendar() async {
    final next = await panel<int>(
      context,
      '选择查询日期',
      _RoomCalendar(day, widget.data.today),
    );
    if (mounted && next != null) choose(next);
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: '前一天',
              onPressed: day <= data.today ? null : () => choose(day - 1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Tap(
                onTap: calendar,
                tip: '选择查询日期',
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${fullDay(day)}${day == data.today ? ' · 今天' : ''}',
                          style: style(17, weight: bold),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.expand_more_rounded,
                      color: context.muted,
                      size: 19,
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: '后一天',
              onPressed: () => choose(day + 1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                '仅表示系统可约，现场使用以学校安排为准。',
                style: style(13, color: context.muted),
              ),
            ),
            const SizedBox(width: 8),
            SchoolLink(data, SchoolService.rooms, '教室借用'),
          ],
        ),
        const Divider(),
        if (day < data.today)
          TextButton(
            onPressed: () => choose(data.today),
            child: const Text('回到今天'),
          )
        else if (!requested)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: () => choose(day),
                child: const Text('查询可约时段'),
              ),
            ),
          )
        else
          Expanded(
            child: CampusLookup<ClassroomDay>(
              key: ValueKey(day),
              data: data,
              label: '正在查询教室时段',
              read: () => data.classrooms(day),
              builder: (result, refresh) => _RoomResults(
                result: result,
                after: day == data.today ? data.minute : 0,
                choice: widget.selection,
                refresh: refresh,
              ),
            ),
          ),
      ],
    );
  }
}

class _RoomResults extends StatefulWidget {
  const _RoomResults({
    required this.result,
    required this.after,
    required this.choice,
    required this.refresh,
  });
  final ClassroomDay result;
  final int after;
  final RoomSelection choice;
  final VoidCallback refresh;
  @override
  State<_RoomResults> createState() => _RoomResultsState();
}

class _RoomResultsState extends State<_RoomResults> {
  RoomSelection get choice => widget.choice;
  Set<RoomSlot> get selectedPeriods =>
      choice.periodsFor(widget.result.slots, widget.after);

  Future<void> filter() async {
    final selection = await panel<({int minimum, Set<RoomSlot> periods})>(
      context,
      '时段与容量',
      _RoomFilters(
        widget.result.slots,
        choice.minimum,
        selectedPeriods,
        widget.after,
      ),
    );
    if (selection != null && mounted) {
      setState(() => choice.apply(selection.minimum, selection.periods));
    }
  }

  void reset() => setState(choice.reset);

  @override
  Widget build(BuildContext context) {
    final minimum = choice.minimum, building = choice.building;
    final periods = selectedPeriods;
    final window = choice.suggested;
    final unmatched = window != null && periods.isEmpty;
    final choices = widget.result.buildings;
    if (building != null && !choices.contains(building)) choices.add(building);
    final rows = widget.result.matches(
      building: building,
      minimum: minimum,
      periods: periods,
      after: widget.after,
    );
    final selected = joined([
      if (periods.isNotEmpty)
        periods.length == 1 ? periods.first.label : '${periods.length} 个时段',
      if (minimum > 0) '至少 $minimum 座',
    ]);
    return ListView.builder(
      key: ValueKey((
        building,
        minimum,
        Object.hashAllUnordered(periods),
        window,
      )),
      itemCount: unmatched || rows.isEmpty ? 2 : rows.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              Choose(
                ['全部楼栋', ...choices],
                building == null ? 0 : choices.indexOf(building) + 1,
                (i) => setState(
                  () => choice.building = i == 0 ? null : choices[i - 1],
                ),
                stretched: true,
              ),
              if (window != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    '课间空档  ${window.label}',
                    style: style(14, color: context.muted),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: Tap(
                      onTap: filter,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: [
                          Icon(
                            Icons.tune_rounded,
                            size: 20,
                            color: context.c.primary,
                          ),
                          gap,
                          Flexible(
                            child: Text(
                              selected.isEmpty ? '时段与容量' : selected,
                              style: style(
                                15,
                                color: context.c.primary,
                                weight: semi,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (selected.isNotEmpty || unmatched)
                    TextButton(onPressed: reset, child: const Text('重置')),
                  Tool(Icons.refresh_rounded, '刷新教室', widget.refresh),
                ],
              ),
              if (!unmatched && rows.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 9),
                  child: Text(
                    '${rows.length} 间教室可约',
                    style: style(17, weight: bold),
                  ),
                ),
              const Divider(),
            ],
          );
        }
        if (unmatched) return emptyNote(context, '这段空档没有覆盖完整的可选时段。重置后可查看全天。');
        if (rows.isEmpty) {
          return emptyNote(
            context,
            selected.isEmpty && building == null
                ? '这一天暂未显示可约教室，可切换日期或到学校页面核对。'
                : '没有教室同时满足这些条件。试试其他楼栋、时段或座位数。',
          );
        }
        final room = rows[index - 1];
        final spans = room.available.where((s) => s.end > widget.after);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(room.name, style: style(17, weight: semi)),
                ),
                gap,
                Text(
                  room.seats == null ? '容量未标明' : '${room.seats} 座',
                  style: style(14, color: context.muted),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                for (final slot in spans)
                  Text(
                    slot.label,
                    style: style(
                      14,
                      weight: periods.contains(slot) ? semi : FontWeight.normal,
                      color: periods.contains(slot)
                          ? context.c.primary
                          : context.muted,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(),
          ],
        );
      },
    );
  }
}

class _RoomFilters extends StatefulWidget {
  const _RoomFilters(this.slots, this.seats, this.selected, this.after);
  final List<RoomSlot> slots;
  final Set<RoomSlot> selected;
  final int seats, after;
  @override
  State<_RoomFilters> createState() => _RoomFiltersState();
}

class _RoomFiltersState extends State<_RoomFilters> {
  late final selection = {...widget.selected};
  late int seats = widget.seats;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('最低座位数', style: style(16, weight: bold)),
      gap,
      Choose(
        const ['不限', '30', '50', '80', '100'],
        [0, 30, 50, 80, 100].indexOf(seats),
        (i) => setState(() => seats = [0, 30, 50, 80, 100][i]),
        stretched: true,
      ),
      const SizedBox(height: 18),
      Text('同时可约的时段', style: style(16, weight: bold)),
      const SizedBox(height: 4),
      Text('可多选，留空查看全天。', style: style(14, color: context.muted)),
      gap,
      Wrap(
        spacing: 8,
        runSpacing: 2,
        children: [
          for (final slot in {...widget.slots, ...widget.selected})
            FilterChip(
              label: Text(slot.label),
              showCheckmark: false,
              selected: selection.contains(slot),
              onSelected:
                  (slot.end <= widget.after || !widget.slots.contains(slot)) &&
                      !selection.contains(slot)
                  ? null
                  : (v) => setState(() {
                      if (v) {
                        selection.add(slot);
                      } else {
                        selection.remove(slot);
                      }
                    }),
            ),
        ],
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          TextButton(
            onPressed: () => setState(() {
              seats = 0;
              selection.clear();
            }),
            child: const Text('重置'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop((minimum: seats, periods: selection)),
            child: const Text('应用筛选'),
          ),
        ],
      ),
    ],
  );
}

class _RoomCalendar extends StatefulWidget {
  const _RoomCalendar(this.selected, this.today);
  final int selected, today;
  @override
  State<_RoomCalendar> createState() => _RoomCalendarState();
}

class _RoomCalendarState extends State<_RoomCalendar> {
  late DateTime first = DateTime.utc(
    date(widget.selected).year,
    date(widget.selected).month,
  );
  @override
  Widget build(BuildContext context) {
    final offset = first.weekday - 1;
    final count = DateTime.utc(first.year, first.month + 1, 0).day;
    void move(int delta) =>
        setState(() => first = DateTime.utc(first.year, first.month + delta));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: '上个月',
              onPressed: dayIndex(first) > widget.today ? () => move(-1) : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Center(
                child: Text(
                  '${first.year} 年 ${first.month} 月',
                  style: style(18, weight: bold),
                ),
              ),
            ),
            IconButton(
              tooltip: '下个月',
              onPressed: () => move(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        Row(
          children: [
            for (final s in '一二三四五六日'.split(''))
              Expanded(child: Center(child: small(s, context, size: 14))),
          ],
        ),
        gap,
        for (int w = 0; w * 7 < offset + count; w++)
          Row(
            children: [
              for (int i = 0; i < 7; i++)
                Expanded(child: cell(w * 7 + i - offset, count)),
            ],
          ),
        TextButton(
          onPressed: () => Navigator.pop(context, widget.today),
          child: const Text('回到今天'),
        ),
      ],
    );
  }

  Widget cell(int n, int length) {
    if (n < 0 || n >= length) return const SizedBox.shrink();
    final value = dayIndex(first) + n;
    return Tap(
      onTap: value >= widget.today ? () => Navigator.pop(context, value) : null,
      fill: value == widget.selected ? context.c.primaryContainer : null,
      child: SizedBox(
        height: 44,
        child: Center(
          child: Text(
            '${n + 1}',
            style: style(
              16,
              color: value < widget.today
                  ? context.c.outlineVariant
                  : value == widget.selected
                  ? context.c.primary
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
