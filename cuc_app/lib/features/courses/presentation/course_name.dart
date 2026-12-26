import 'dart:math' as math;

import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:material_ui/material_ui.dart';

Widget courseName(
  BuildContext c,
  String name,
  double size, {
  Color? color,
  bool cell = false,
}) {
  final (prefix, title) = splitTitle(name);
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (prefix.isNotEmpty)
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            prefix.substring(0, prefix.length - 1),
            style: style(
              cell ? 12 : math.max(14, size * .70),
              color: color?.withValues(alpha: .85) ?? c.muted,
            ),
            maxLines: 1,
          ),
        ),
      Text(
        title,
        style: style(size, color: color, weight: bold),
        maxLines: cell ? 2 : null,
        overflow: cell ? TextOverflow.ellipsis : null,
      ),
    ],
  );
}
