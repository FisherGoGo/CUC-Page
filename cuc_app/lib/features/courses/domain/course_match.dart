import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';

String _section(String s) => s.replaceFirst(RegExp('^0+'), '');

extension CourseMatch on AccountLesson {
  LmsCourse? resolve(CourseBook? book) {
    if (book == null) return null;
    final exact = book.courses.where((c) => c.name == label);
    if (exact.length == 1) return exact.single;
    final possible = book.courses.where((c) {
      final (prefix, title) = splitTitle(c.name);
      final klass = RegExp(r'\[([^\]]+)\]$').firstMatch(title)?[1];
      if (section.isNotEmpty &&
          klass != null &&
          _section(section) != _section(klass)) {
        return false;
      }
      if (code.isNotEmpty && prefix.isNotEmpty) return prefix == '$code-';
      return shortTitle(c.name) == shortTitle(name);
    });
    return possible.length == 1 ? possible.single : null;
  }
}
