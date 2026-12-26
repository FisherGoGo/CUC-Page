import 'package:cuc_page/app/sync/campus_repository.dart';
import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/storage/cache_frame.dart';
import 'package:cuc_page/core/sync/contracts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final date = DateTime.utc(2026, 12, 31, 12);
  DateTime after(int days) => date.add(Duration(days: days));
  const courses = CampusPart.courses;
  const exams = CampusPart.exams;
  Json book({
    int semester = 10,
    String name = '合成课程',
    String? error,
    bool empty = false,
  }) => {
    'schema': 'cuc-courses/1',
    'courses': [
      {
        'id': 11,
        'name': name,
        'semester': {'id': semester},
        'warnings': [
          if (error != null) ...[
            'attendance $error',
            'grading $error',
            'activities $error',
          ],
        ],
        'attendance': error != null
            ? null
            : [
                if (!empty)
                  {
                    'title': '第一次',
                    'rollcall_status': 'finished',
                    'student_status': 'on_call',
                  },
              ],
        'grading': error != null
            ? null
            : [
                if (!empty) {'name': '期末', 'percentage': 40},
              ],
        'homeworks': error != null
            ? null
            : [
                {'id': 8, 'title': '实验', 'description': '旧正文'},
              ],
      },
    ],
  };
  const broken = 'HTTP_503';
  CampusRepository fresh() =>
      CampusRepository()..accept(courses, book(), date, date);
  test('transient course failures keep original stamps through repeated attempts and restart', () {
    final repo = fresh()
      ..accept(courses, book(error: broken), after(1), after(1))
      ..accept(courses, book(error: 'READ_FAILED'), after(2), after(2));
    final decoded = CacheFrame.decode(repo.snapshot().encode());
    final restored = CampusRepository()..restore(decoded, after(3));
    for (final source in [repo, restored]) {
      final c = source.book!.courses.single;
      expect(c.attendance!.single.status, '已到');
      expect(c.grading!.single.percent, 40);
      expect(c.attendanceCachedAt, date);
      expect(c.gradingCachedAt, date);
      expect(c.homeworks, isNull);
      expect(source.work, isEmpty);
      expect(source.updated[courses], after(2));
      expect(source.issues[courses], SyncIssue.partial);
    }
    final late = CampusRepository()..restore(decoded, after(8));
    expect(late.book!.courses.single.attendance, isNull);
    expect(late.book!.courses.single.grading, isNull);
    restored.accept(courses, book(empty: true), after(4), after(4));
    expect(restored.book!.courses.single.attendance, isEmpty);
    expect(restored.book!.courses.single.attendanceCachedAt, isNull);
    expect(restored.issues, isEmpty);
  });

  test('a change of course or scope, permission or server shape cannot borrow cached rows', () {
    for (final response in [
      book(error: 'ACCESS_DENIED'),
      book(error: 'COURSE_MISMATCH'),
      book(error: 'EXPECTED_ARRAY'),
      book(error: 'STUDENT_MISMATCH'),
      book(error: broken, semester: 11),
      book(error: broken, name: '重名编号'),
    ]) {
      final repo = fresh()..accept(courses, response, after(1), after(1));
      expect(repo.book!.courses.single.attendance, isNull);
      expect(repo.book!.courses.single.grading, isNull);
      expect(repo.work, isEmpty);
    }
  });

  test('a revoked course permission also discards its historical copy', () {
    final repo = fresh()
      ..accept(courses, book(error: 'ACCESS_DENIED'), after(1), after(1));
    expect(repo.snapshot().previous, isEmpty);
    expect(repo.snapshot().encode(), isNot(contains('旧正文')));
  });

  Json schedule({int term = 6, String? error}) => {
    'term': {'id': term},
    'exams': [
      if (error != null) {'KCH': '001', 'KCM': '已安排'},
    ],
    'pendingExams': error != null
        ? null
        : [
            {'KCH': '001', 'KCM': '已安排'},
            {'KCH': '002', 'KCM': '尚待安排'},
          ],
    'warnings': [if (error != null) 'pendingExams $error'],
  };
  test('cached pending exams exclude already scheduled courses and carry their origin', () {
    final repo = CampusRepository()
      ..accept(exams, schedule(), date, date)
      ..accept(exams, schedule(error: broken), after(1), after(1));
    expect(repo.exams!.pending!.single.code, '002');
    expect(repo.exams!.pending!.single.cachedAt, date);
    expect(repo.exams!.scheduled.single.cachedAt, isNull);
    expect(repo.issues[exams], SyncIssue.partial);
    expect(repo.alerts, isEmpty);
    final copy = CampusRepository()
      ..restore(CacheFrame.decode(repo.snapshot().encode()), after(2));
    expect(copy.exams!.pending!.single.cachedAt, date);
    expect(copy.exams!.pending!.single.when, contains('上次记录'));
    copy.accept(exams, schedule(term: 7, error: broken), after(3), after(3));
    expect(copy.exams!.pending, isNull);
    repo.accept(exams, schedule(error: 'COUNT_MISMATCH'), after(2), after(2));
    expect(repo.exams!.pending, isNull);
  });
}
