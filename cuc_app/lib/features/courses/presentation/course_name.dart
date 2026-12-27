import 'dart:math' as math;

import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:material_ui/material_ui.dart';

Widget courseName(BuildContext c, String name, double size) {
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
            style: style(math.max(14, size * .70), color: c.muted),
            maxLines: 1,
          ),
        ),
      Text(title, style: style(size, weight: bold)),
    ],
  );
}
