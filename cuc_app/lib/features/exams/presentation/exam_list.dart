import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/pane_list.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

class ExamList extends StatelessWidget {
  const ExamList(this.source, {super.key});
  final ExamSchedule source;
  @override
  Widget build(BuildContext context) {
    final scheduled = source.scheduled;
    final pending = source.pending;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850),
        child: PaneList(
          padding: const EdgeInsets.symmetric(vertical: 16),
          children: [
            if (source.hasWarnings && pending?.firstOrNull?.cachedAt == null)
              emptyNote(context, '部分考试信息未能核实，请核对教务系统。'),
            Text('已排考试  ${scheduled.length}', style: style(17, weight: bold)),
            for (final row in scheduled) examTile(context, row),
            if (scheduled.isEmpty) emptyNote(context, '暂无已排考试'),
            const SizedBox(height: 18),
            Text(
              pending != null ? '待排考试  ${pending.length}' : '待排考试',
              style: style(17, weight: bold),
            ),
            if (pending?.firstOrNull?.cachedAt case final at?)
              emptyNote(context, '待排名单暂未更新，以下为 ${syncStamp(at)} 的记录。请核对教务系统。'),
            if (pending == null)
              emptyNote(context, '待排信息暂不可用')
            else if (pending.isEmpty)
              emptyNote(context, '暂无待排考试')
            else
              for (final row in pending) examTile(context, row),
          ],
        ),
      ),
    );
  }
}

Widget examTile(BuildContext context, ExamEntry row) => summaryTile(
  context,
  Icon(Icons.event_note_outlined, color: context.c.primary),
  row.title,
  joined([row.when, row.room]),
  () => showExam(context, row),
);

void showExam(BuildContext context, ExamEntry row) =>
    showDetails(context, row.pending ? '待排考试' : '考试详情', row.title, [
      Fact(Icons.schedule_rounded, row.when.isEmpty ? '时间待确认' : row.when),
      if (row.cachedAt case final at?)
        Fact(Icons.history_rounded, '上次记录  ${syncStamp(at)}，请核对教务系统'),
      if (row.room.isNotEmpty) Fact(Icons.place_outlined, row.room),
      if (row.seat.isNotEmpty)
        Fact(Icons.event_seat_outlined, '座位号  ${row.seat}'),
      if (row.info.isNotEmpty) Fact(Icons.info_outline_rounded, row.info),
    ]);
