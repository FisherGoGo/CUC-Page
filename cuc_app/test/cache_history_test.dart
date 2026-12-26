import 'dart:convert';

import 'package:cuc_page/app/sync/cache_history.dart';
import 'package:cuc_page/app/sync/campus_repository.dart';
import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/storage/cache_frame.dart';
import 'package:cuc_page/core/sync/contracts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final date = DateTime.utc(2026, 12, 31, 12);
  DateTime after(int minutes) => date.add(Duration(minutes: minutes));
  const tasks = CampusPart.tasks;
  const courses = CampusPart.courses;
  Json list(String title) => {
    'courseTasks': [
      {'id': 7, 'title': title},
    ],
  };
  CampusRepository twoVersions() => CampusRepository()
    ..accept(tasks, list('甲'), date, date)
    ..accept(tasks, list('乙'), after(1), date);

  test('one distinct backup rotates only on complete changes', () {
    final repo = twoVersions()..accept(tasks, list('乙'), after(2), date);
    expect(repo.snapshot().previous[tasks]!.at, date);
    repo.accept(
      tasks,
      {
        ...list('丙'),
        'warnings': ['partial'],
      },
      after(3),
      date,
    );
    final frame = CacheFrame.decode(repo.snapshot().encode());
    expect(frame.previous[tasks]!.at, after(2));
    expect(frame.previous[tasks]!.value, list('乙'));
    expect(frame.retry, {tasks});
    final restored = CampusRepository()..restore(frame, after(4));
    restored.accept(tasks, list('丁'), after(5), date);
    expect(restored.snapshot().previous[tasks]!.value, list('乙'));
    restored.clear();
    expect(restored.cached, isEmpty);
    expect(restored.snapshot().previous, isEmpty);
  });

  test('keep invalid cache fields isolated and retry a recovered primary', () {
    final repo = twoVersions()
      ..accept(
        CampusPart.exams,
        {'exams': [], 'pendingExams': []},
        after(2),
        date,
      );
    for (final damaged in [
      null,
      {'at': '!', 'value': list('损坏')},
      {
        'at': after(1).toIso8601String(),
        'value': {
          'courseTasks': [{}],
        },
      },
    ]) {
      final Json payload = jsonDecode(repo.snapshot().encode());
      payload['tasks'] = damaged;
      final restored = CampusRepository()
        ..restore(CacheFrame.decode(jsonEncode(payload)), after(3));
      expect(restored.work.single.title, '甲');
      expect(restored.updated[tasks], date);
      expect(restored.exams?.scheduled, isEmpty);
      expect(restored.cached, {tasks, CampusPart.exams});
      expect(restored.recovered, {tasks});
      expect(restored.issues, {tasks: SyncIssue.recovered});
      expect(restored.snapshot().retry, {tasks});
      expect(restored.snapshot().previous, isEmpty);
      restored.accept(tasks, list('新'), after(4), date);
      expect(restored.cached, {CampusPart.exams});
      expect(restored.recovered, isEmpty);
      expect(restored.issues, isEmpty);
      expect(restored.snapshot().previous, isEmpty);
    }
  });

  test('bad backup, future backup and obsolete backup cannot be promoted', () {
    final primary = SavedPart(after(3), {
      'courseTasks': [{}],
    });
    for (final old in [
      SavedPart(date, {'courseTasks': 'invalid'}),
      SavedPart(after(4), list('未来')),
      SavedPart(date.subtract(CacheHistory.retention), list('过期')),
    ]) {
      final frame = CacheFrame(
        records: {tasks: primary},
        previous: {tasks: old},
        handled: {},
        alerts: {},
      );
      final copy = CampusRepository()..restore(frame, after(6));
      expect(copy.tasks, isNull);
      expect(copy.issues[tasks], SyncIssue.incomplete);
      expect(copy.recovered, isEmpty);
    }
  });

  test('age and byte budgets evict history, never primary or local marks', () {
    final repo = twoVersions()..toggle('本机"标记\n🙂');
    final backup = repo.snapshot();
    expect(backup.previous, hasLength(1));
    final compact = CacheFrame.decode(backup.encode(byteLimit: 1));
    expect(compact.previous, isEmpty);
    expect(compact.records[tasks]!.value, list('乙'));
    expect(compact.handled, repo.handled);
    final expired = date.add(const Duration(days: 8));
    final later = repo.snapshot(instant: expired);
    expect(later.previous, isEmpty);
    expect(later.records[tasks]!.at, after(1));
    final huge = CampusRepository()
      ..accept(
        tasks,
        list('大' * (CacheHistory.maxBytesPerPart ~/ 3 + 1)),
        date,
        date,
      )
      ..accept(tasks, list('短'), after(1), date);
    expect(huge.snapshot().previous, isEmpty);
    expect(huge.work.single.title, '短');
  });

  test('backup cannot restore homework bodies or attachments or mix terms', () {
    Json book(int semester, String title) => {
      'schema': 'cuc-courses/1',
      'courses': [
        {
          'id': 9,
          'name': '数据分析',
          'semester': {'id': semester},
          'homeworks': [
            {
              'id': 1,
              'title': title,
              'description': '不可恢复的正文',
              'uploads': [
                {'id': 8, 'name': '不可恢复的附件'},
              ],
            },
          ],
          'resources': [
            {'id': 2, 'name': '不可恢复的资料'},
          ],
        },
      ],
    };
    final repo = CampusRepository()
      ..accept(courses, book(12, '第一周'), date, date)
      ..accept(courses, book(12, '第二周'), after(1), date);
    final old = repo.snapshot().previous[courses]!;
    expect(old.body, isNot(contains('不可恢复')));
    final restored = CampusRepository()
      ..restore(
        CacheFrame(
          records: {},
          previous: {courses: old},
          handled: {},
          alerts: {},
        ),
        after(2),
      );
    expect(restored.work.single.title, '第一周');
    expect(restored.work.single.locked, isTrue);
    expect(restored.work.single.description, isEmpty);
    repo.accept(courses, book(13, '新学期'), after(2), date);
    expect(repo.snapshot().previous, isEmpty);
    expect(
      CacheHistory.sameScope(
        CampusPart.exams,
        {
          'term': {'id': 'A'},
        },
        {
          'term': {'id': 'B'},
        },
      ),
      isFalse,
    );
    expect(
      CacheHistory.sameScope(
        CampusPart.audit,
        {'plan': 'A', 'term': '1'},
        {'plan': 'B', 'term': '1'},
      ),
      isFalse,
    );
    expect(
      CacheHistory.sameScope(
        CampusPart.timetable,
        {
          'calendar': {'XQKSRQ': '2026-09-01'},
        },
        {
          'calendar': {'XQKSRQ': '2027-03-01'},
        },
      ),
      isFalse,
    );
  });
}
