import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:material_ui/material_ui.dart';

class DateMarker extends StatelessWidget {
  const DateMarker({
    super.key,
    required this.day,
    required this.selected,
    required this.today,
    required this.diameter,
    required this.fontSize,
  });
  final int day, selected, today;
  final double diameter, fontSize;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: context.still ? Duration.zero : const Duration(milliseconds: 155),
    curve: Curves.easeOutCubic,
    width: diameter,
    height: diameter,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: day == selected ? context.c.primary : null,
      border: day == today && day != selected
          ? Border.all(color: context.c.primary)
          : null,
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        '${date(day).day}',
        style: style(
          fontSize,
          weight: semi,
          color: day == selected ? context.c.onPrimary : null,
        ),
      ),
    ),
  );
}
