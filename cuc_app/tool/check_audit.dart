// Stream a filtered audit snapshot into the same model the app uses.
// Only counts and boolean comparisons are written to stdout.
import 'dart:convert';
import 'dart:io';

import 'package:cuc_page/features/academic/domain/audit_snapshot.dart';

Future<void> main() async {
  try {
    const prefix = 'CUC_AUDIT=';
    AuditSnapshot? found;
    await for (final line
        in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
      if (!line.startsWith(prefix)) continue;
      if (found != null) throw const FormatException();
      found = AuditSnapshot.parse(utf8.encode(line.substring(prefix.length)));
    }
    final data = found;
    if (data == null) throw const FormatException();
    final list = data.nodes;
    final ok =
        list.isNotEmpty &&
        !data.hasWarnings &&
        list.every(
          (r) =>
              !r.hasIssues &&
              r.rule != null &&
              r.children.every((i) => list[i].parentCode == r.code),
        );
    stdout.writeln(
      jsonEncode({
        'ok': ok,
        'nodes': list.length,
        'roots': data.roots.length,
        'courseRules': list.where((r) => (r.requiredCourses ?? 0) > 0).length,
        'groupRules': list.where((r) => (r.requiredGroups ?? 0) > 0).length,
        'ruleTexts': list.where((r) => r.rule?.description != null).length,
        'includesYear': data.year != null,
        'totals': [
          data.earned,
          data.needed,
          data.remaining,
          data.enrolled,
        ].every((v) => v != null),
      }),
    );
    if (!ok) exitCode = 1;
  } catch (_) {
    stdout.writeln('{"ok":false}');
    exitCode = 2;
  }
}
