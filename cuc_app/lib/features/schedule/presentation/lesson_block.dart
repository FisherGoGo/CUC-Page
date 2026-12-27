import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/features/schedule/presentation/lesson_detail.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:material_ui/material_ui.dart';

class LessonBlock extends StatelessWidget {
  const LessonBlock({
    super.key,
    required this.sync,
    required this.lesson,
    required this.onOpen,
    this.phone = false,
    this.selected = false,
  });
  final CampusData sync;
  final AccountLesson lesson;
  final ValueChanged<AccountLesson> onOpen;
  final bool phone, selected;
  @override
  Widget build(BuildContext context) {
    final l = lesson;
    final ink = lessonColor(context, sync, l);
    final color = selected
        ? context.night
              ? const Color(0xffa5d6ff)
              : const Color(0xff13559d)
        : ink;
    final text = selected
        ? (context.night ? const Color(0xff101f36) : Colors.white)
        : context.c.onSurface;
    return Tap(
      tip: '${l.label}  ${l.room}',
      onTap: () => onOpen(l),
      radius: 7,
      fill: selected ? color : context.tint(color, context.night ? .17 : .12),
      child: Container(
        alignment: Alignment.centerLeft,
        padding: EdgeInsets.symmetric(
          horizontal: phone ? 14 : 4,
          vertical: phone ? (context.pageWidth < 400 ? 11 : 14) : 4,
        ),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: color, width: phone ? 4 : 3),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              splitTitle(l.label).$2,
              style: style(phone ? 18 : 14, color: text, weight: bold),
              maxLines: phone ? null : 2,
              overflow: phone ? null : TextOverflow.ellipsis,
            ),
            SizedBox(height: phone ? 10 : 4),
            if (phone)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 14,
                runSpacing: 4,
                children: [
                  Text(l.room, style: style(15, weight: semi)),
                  if (lessonChange(sync, l).isNotEmpty)
                    Text(
                      changeLabel(sync, l),
                      style: style(13, color: context.c.primary, weight: semi),
                    ),
                ],
              )
            else ...[
              Text(
                l.room,
                style: style(13, color: text, weight: semi),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (lessonChange(sync, l).isNotEmpty)
                Text(
                  changeLabel(sync, l),
                  style: style(
                    12,
                    weight: semi,
                    color: selected ? text : context.c.primary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
