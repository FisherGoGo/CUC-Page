// Stream a selected, already-filtered snapshot directly into the app parser.
// Never print raw data, titles, file names, numeric identifiers or marks.
import 'dart:convert';
import 'dart:io';

import 'package:cuc_page/features/courses/domain/course_book.dart';

Future<void> main() async {
  try {
    const prefix = 'CUC_BOOK=';
    CourseBook? book;
    await for (final line
        in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
      if (!line.startsWith(prefix)) continue;
      if (book != null) throw const FormatException();
      book = CourseBook.parse(utf8.encode(line.substring(prefix.length)));
    }
    if (book == null) throw const FormatException();
    final list = book.courses;
    final ok = list.every(
      (e) =>
          e.resources != null &&
          e.homeworks != null &&
          e.grading != null &&
          e.attendance != null,
    );
    final homework = list.expand((e) => e.homeworks ?? const <LmsWork>[]);
    stdout.writeln(
      jsonEncode({
        'ok': ok,
        'loaded': list.length,
        'resources': list
            .expand((e) => e.resources ?? const <LmsFile>[])
            .length,
        'homeworks': homework.length,
        'dates': homework.where((e) => e.due != null).length,
        'restricted': homework.where((e) => e.restricted).length,
        'attendance': list
            .expand((e) => e.attendance ?? const <RollCall>[])
            .length,
        'gradedGroups': list
            .expand((e) => e.grading ?? const <ScoreGroup>[])
            .length,
      }),
    );
    if (!ok) exitCode = 1;
  } catch (_) {
    stdout.writeln('{"ok":false}');
    exitCode = 2;
  }
}
