import 'dart:convert';

import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/generated/readers.g.dart';

/// Module to visit on an academic permission response and the resource that
/// signals the app has finished loading the student's context.
typedef Module = ({String name, String readyPath});

/// One exhaustive definition per query. No fallback to a different site.
final class ReaderRequest {
  const ReaderRequest({
    this.options = const {},
    this.module,
    this.semester = false,
    this.timeout = const Duration(seconds: 50),
  });

  final Map<String, Object> options;
  final Module? module;
  final bool semester;
  final Duration timeout;

  static const _slow = Duration(seconds: 150);

  static ReaderRequest forPart(CampusPart part) => switch (part) {
    CampusPart.timetable => const ReaderRequest(
      options: {'week': 'current', 'includeTerm': true},
      module: (name: 'wdkb', readyPath: '/modules/jshkcb/dqxnxq.do'),
    ),
    CampusPart.exams => const ReaderRequest(
      options: {'includePending': true},
      module: (
        name: 'studentWdksapApp',
        readyPath: '/modules/wdksap/dqxnxq.do',
      ),
    ),
    CampusPart.audit => const ReaderRequest(
      options: {'includeRules': true},
      module: (name: 'xywccx', readyPath: '/modules/xywccx/cxxsscfa.do'),
      timeout: _slow,
    ),
    CampusPart.tasks => const ReaderRequest(),
    CampusPart.courses => const ReaderRequest(semester: true, timeout: _slow),
  };

  static String expression(CampusPart part) {
    final request = forPart(part);
    final reader = switch (part.site) {
      CampusSite.academic => academicReader,
      CampusSite.lms => lmsReader,
    };
    if (request.semester) return '$semesterReader($reader)';
    final args = {'part': part.name, 'client': true, ...request.options};
    return '$reader(${jsonEncode(args)})';
  }

  static String group(String plan, String id, int page) {
    final params = jsonEncode({
      'client': true,
      'part': 'group',
      'expectedPlan': plan,
      'groupId': id,
      'pageNumber': page,
    });
    return '$academicReader($params)';
  }

  static String confirmation(String module) =>
      '$studentContext(${jsonEncode(module)})';

  static String service(Map<String, Object> args) =>
      '$serviceReader(${jsonEncode(args)})';

  static String bulletins({required bool platform, required int page}) {
    final params = jsonEncode({
      'client': true,
      'part': 'bulletins',
      'scope': platform ? 'platform' : 'term',
      'page': page,
    });
    return '$lmsReader($params)';
  }

  static String learning(String courseId) {
    final params = jsonEncode({
      'client': true,
      'part': 'learning',
      'courseId': courseId,
    });
    return '$lmsReader($params)';
  }

  static String taskDetail(String courseId, String id, {required bool quiz}) {
    final params = jsonEncode({
      'client': true,
      'part': 'detail',
      'task': {
        'course_id': courseId,
        'id': id,
        'type': quiz ? 'exam' : 'homework',
      },
    });
    return '$lmsReader($params)';
  }
}
