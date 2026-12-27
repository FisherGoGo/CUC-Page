import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/today/application/day_agenda.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:material_ui/material_ui.dart';

typedef RoomShortcut = void Function(int day, ({int start, int end}) gap);

/// The agenda and day timetable share the same shortcut and touch target.
class FreePeriodRow extends StatelessWidget {
  const FreePeriodRow(
    this.agenda,
    this.period, {
    super.key,
    required this.inset,
    required this.onRooms,
  });
  final DayAgenda agenda;
  final FreePeriod period;
  final double inset;
  final RoomShortcut? onRooms;

  @override
  Widget build(BuildContext context) {
    final wide = context.wide;
    final FreePeriod(:minutes, :at) = period;
    return Padding(
      padding: EdgeInsets.only(left: inset, top: 3, bottom: 3),
      child: Row(
        children: [
          SizedBox(width: wide ? 20 : 10, child: const Divider()),
          gap,
          Expanded(
            child: Text(
              agenda.current && at == agenda.minute
                  ? '还空闲 ${duration(minutes)}'
                  : '空档  ${duration(minutes)}',
              style: style(wide ? 14 : 12, color: context.muted),
            ),
          ),
          if (onRooms != null)
            Tap(
              onTap: () =>
                  onRooms!(agenda.selected, (start: at, end: at + minutes)),
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '查教室',
                    style: style(
                      wide ? 15 : 13,
                      color: context.c.primary,
                      weight: semi,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 17,
                    color: context.c.primary,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
