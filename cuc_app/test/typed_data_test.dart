import 'dart:convert';
import 'dart:io';

import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/exams/domain/exam_changes.dart';
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/domain/pending_task.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('unknown exam times stay readable but never sort as midnight', () {
    const row = {'KCM': '写作', 'KSRQ': '2026-12-01'};
    final schedule = ExamSchedule.fromJson({
      'exams': [
        {...row, 'KSSJMS': '下午场'},
        {...row, 'KSSJMS': '14:00 – 16:00'},
        {...row, 'KSSJMS': '9：15-10：45', 'ZWH': '01'},
        {...row, 'KSRQ': '2026-11-31', 'KSSJMS': '25:15'},
      ],
      'pendingExams': [],
    });
    expect(schedule.scheduled.map((e) => e.start), [555, 840, null, null]);
    expect(schedule.scheduled.first.seat, '01');
    expect(schedule.scheduled[2].when, contains('下午场'));
    expect(schedule.scheduled.last.day, isNull);
    expect(() => schedule.scheduled.clear(), throwsUnsupportedError);
    expect(schedule.pending, isEmpty);
    expect(schedule.partial, isFalse);
  });

  test('missing pending exams and new terms do not generate cancellations', () {
    final old = ExamSchedule.fromJson({
      'exams': [
        {'KCM': '口语', 'KSRQ': '2026-12-16'},
      ],
      'term': {'id': 1},
      'pendingExams': [],
    });
    final unconfirmed = ExamSchedule.fromJson({'exams': [], 'term': 1});
    final next = ExamSchedule.fromJson({
      'exams': [],
      'term': 2,
      'pendingExams': [],
    });
    expect(unconfirmed.pending, isNull);
    expect(unconfirmed.partial, isTrue);
    expect(examChanges(old, unconfirmed, 0), isEmpty);
    expect(examChanges(old, next, 0), isEmpty);
    expect(
      () => ExamSchedule.fromJson({
        'exams': [42],
      }),
      throwsFormatException,
    );
  });

  test(
    'LMS pending and course timestamps use identical sub-second precision',
    () {
      const when = '2026-12-08T23:11:12.123456+08:00';
      final item = PendingTask.fromJson({
        'id': 1,
        'course_id': 4,
        'title': '实验',
        'is_locked': false,
        'end_time': when,
      });
      final catalog = CourseBook.fromJson({
        'schema': 'cuc-courses/1',
        'courses': [
          {
            'id': 4,
            'name': '网络',
            'homeworks': [
              {'id': 1, 'title': '实验', 'deadline': when, 'description': '说明'},
            ],
          },
        ],
      });
      final merged = assignments(catalog, [item]);
      expect(merged.single.description, '说明');
      expect(merged.single.due?.microsecond, 456);
      expect(() => merged.clear(), throwsUnsupportedError);
    },
  );

  test(
    'saving appearance preserves existing values and the last change wins',
    () async {
      final dir = await Directory.systemTemp.createTemp('cuc-page-prefs-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/preview-v2.json');
      await file.writeAsString(
        '{"dark":true,"personal":[{"id":"old"}],"future":5}',
      );
      final prefs = AppPreferences(file);
      addTearDown(prefs.dispose);
      await prefs.restore();
      expect(prefs.dark, isTrue);
      prefs.setReduced(true);
      prefs.setDark(false);
      await prefs.flushed;
      final result = jsonDecode(await file.readAsString());
      expect(result['dark'], isFalse);
      expect(result['reduced'], isTrue);
      expect(result['future'], 5);
      expect(result['personal'].single['id'], 'old');
    },
  );
}
