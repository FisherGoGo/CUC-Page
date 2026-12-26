import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../tool/reader_check.dart';

const _secret = 'synthetic-only';
const _task = {
  'id': 42,
  'course_id': '900719925474099399',
  'type': 'homework',
  'title': _secret,
  'end_time': '2031-12-31T16:30:00Z',
  'is_locked': false,
};

Stream<List<int>> _input(String message) =>
    Stream.fromIterable(utf8.encode(message).map((b) => [b]));

Future<Map<String, Object>> _run(Map<String, Object?> data) =>
    checkReaderStream(
      _input('banner $_secret\r\nCUC_INPUT=${jsonEncode(data)}\r\nfooter\n'),
    );

void main() {
  test(
    'matches full reader snapshot while exposing only fixed counters and flags',
    () async {
      final result = await _run({
        'portal': {
          'signedIn': true,
          'lessonEvents': [],
          'calendarEvents': [],
          'courseTasks': [
            {..._task, 'id': '42', 'end_time': '2032-01-01T00:30:00+08:00'},
          ],
        },
        'timetable': {
          'week': 6,
          'calendar': {},
          'changes': [],
          'periods': [
            {'DM': '02', 'KSSJ': '08:55', 'JSSJ': '09:40'},
            {'DM': 1, 'KSSJ': '0800', 'JSSJ': '0845'},
          ],
          'classes': [
            {'KSJC': '1', 'JSJC': 2, 'KCM': _secret},
          ],
        },
        'exams': {
          'exams': [
            {'KCM': _secret},
          ],
          'pendingExams': [],
          'warnings': [],
          'examSummary': [
            {'YAPKSKC': 1, 'WAPKSKC': '0'},
          ],
        },
        'progress': {
          'needed': 123.5,
          'earned': 120.5,
          'enrolled': 2,
          'remaining': 3,
        },
        'lms': {
          'courseTasks': [_task],
        },
        'detail': {
          'task': _task,
          'detail': {
            'description': '合成说明',
            'uploads': [
              {'name': _secret},
            ],
          },
        },
        _secret: _secret,
      });
      expect(result['ok'], true);
      expect(result['complete'], true);
      expect((result['taskMatch'] as Map)['matched'], 1);
      expect((result['timetable'] as Map)['classTimesResolved'], 1);
      expect((result['exams'] as Map)['pendingKnown'], true);
      expect((result['exams'] as Map)['pendingExams'], 0);
      expect((result['detail'] as Map)['uploads'], 1);
      final output = jsonEncode(result);
      for (final marker in [
        _secret,
        '合成说明',
        '2031-',
        '123.5',
        '900719925474099399',
      ]) {
        expect(output, isNot(contains(marker)));
      }
    },
  );

  test('Beijing cutoff crosses calendar boundaries and rejects overflows', () {
    final value = beijingDeadline(_task['end_time'])!;
    expect(
      [value.year, value.month, value.day, value.hour, value.minute],
      [2032, 1, 1, 0, 30],
    );
    expect(value, beijingDeadline('2032-01-01 00:30:00'));
    expect(value, beijingDeadline('2031-12-31T11:30:00-0500'));
    expect(beijingDeadline('2031-02-29T21:40:00Z'), isNull);
    expect(beijingDeadline('2031-01-31T25:30:00Z'), isNull);
  });

  test(
    'unknown pending count is not an empty list and warnings never escape',
    () async {
      final result = await _run({
        'exams': {
          'exams': [],
          'pendingExams': null,
          'warnings': [_secret],
        },
      });
      expect(result['ok'], false);
      final exams = result['exams'] as Map;
      expect(exams['pendingKnown'], false);
      expect(exams.containsKey('pendingExams'), false);
      expect(exams['warnings'], 1);
      expect(jsonEncode(result), isNot(contains(_secret)));
    },
  );

  test('detects missing periods, duplicated tasks, count mismatches and unearned credits', () async {
    final result = await _run({
      'timetable': {
        'periods': [
          {'DM': 1, 'KSSJ': '0800', 'JSSJ': '0845'},
        ],
        'classes': [
          {'KSJC': 1, 'JSJC': 2},
        ],
      },
      'portal': {
        'signedIn': true,
        'courseTasks': [_task],
      },
      'lms': {
        'courseTasks': [_task, _task],
      },
      'detail': {
        'task': _task,
        'detail': {'deadline': '2034-01-01T15:00:00Z', 'uploads': []},
      },
      'progress': {'needed': 100, 'earned': 87, 'enrolled': 4, 'remaining': 9},
      'exams': {
        'exams': [],
        'pendingExams': [],
        'warnings': [],
        'examSummary': [
          {'YAPKSKC': 0, 'WAPKSKC': 1},
        ],
      },
    });
    for (final key in [
      'timetable',
      'taskMatch',
      'lms',
      'detail',
      'progress',
      'exams',
    ]) {
      expect((result[key] as Map)['ok'], false);
    }
    expect((result['detail'] as Map)['deadlineMatches'], false);
    expect((result['exams'] as Map)['summaryMatches'], false);
  });

  test('partial snapshots are marked incomplete, parser failures have fixed messages', () async {
    final partial = await _run({
      'progress': {'needed': 3, 'earned': 4, 'enrolled': 1, 'remaining': 0},
    });
    expect(partial['ok'], true);
    expect(partial['complete'], false);
    for (final bad in [
      'prefix CUC_INPUT={}',
      'CUC_INPUT=$_secret',
      'CUC_INPUT={}\nCUC_INPUT={}',
    ]) {
      await expectLater(
        checkReaderStream(_input(bad)),
        throwsA(
          isA<ReaderInputException>().having(
            (e) => e.toString(),
            'message',
            'ReaderInputException',
          ),
        ),
      );
    }
  });
}
