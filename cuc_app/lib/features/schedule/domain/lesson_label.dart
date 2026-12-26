import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';

extension LessonLabel on AccountLesson {
  String get label {
    if (splitTitle(name).$1.isNotEmpty) return name;
    final prefix = code.isEmpty ? '' : '$code-';
    final suffix = section.isEmpty || name.endsWith(']')
        ? ''
        : '[${section.padLeft(2, '0')}]';
    return '$prefix$name$suffix';
  }

  String get hours => '${time(start)} – ${time(end)}';
  String get eventKey => '$day/$firstPeriod/$lastPeriod/$code/$name/$section';
  String get keyName => classId.isNotEmpty ? classId : '$code/$name/$section';
}
