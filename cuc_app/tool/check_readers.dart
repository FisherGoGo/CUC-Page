import 'dart:convert';
import 'dart:io';

import 'reader_check.dart';

Future<void> main() async {
  try {
    final report = await checkReaderStream(stdin);
    stdout.writeln(jsonEncode(report));
    if (report['ok'] != true) exitCode = 1;
  } catch (_) {
    stdout.writeln('{"input":false,"ok":false}');
    exitCode = 2;
  }
}
