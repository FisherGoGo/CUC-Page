import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/courses/domain/course_match.dart';
import 'package:cuc_page/features/exams/domain/exam_changes.dart';
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/features/schedule/domain/timetable_changes.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/domain/pending_task.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const slot = {
    'KCM': '计算机网络',
    'KCH': '2111010021',
    'KXH': 4,
    'JXBID': 'n-4',
    'JASMC': '48教 301',
    'SKXQ': 3,
    'KSJC': 3,
    'JSJC': 4,
  };
  Map<String, dynamic> input(List<Object> rows) => {
    'week': 1,
    'calendar': {'XQKSRQ': '2026-09-07', 'ZZC': 4, 'ZJXZC': 3},
    'periods': [
      for (final (i, p) in cucPeriods.indexed)
        {'DM': i + 1, 'KSSJ': time(p.start), 'JSSJ': time(p.end)},
    ],
    'classes': rows,
  };
  test(
    'teaching masks preserve resolved current week, weekends and empty weeks',
    () {
      final data = input([slot])
        ..addAll({
          'termClasses': [
            {...slot, 'SKXQ': 7, 'SKZC': '110'},
          ],
          'termChanges': [
            {
              'JXBID': 'n-4',
              'XSKXQ': 7,
              'XKSJC': 3,
              'XJSJC': 4,
              'XSKZC': '010',
              'JASMC': '旧楼',
              'XJASMC': '48教 301',
            },
          ],
        });
      final first = AccountWeek.parse(data);
      final term = AccountWeek.semester(data, first);
      expect(term.length, 4);
      expect(term[first.first], same(first));
      expect(term[first.first]!.items.single.day, first.first + 2);
      final sunday = term[first.first + 7]!.items.single;
      expect(sunday.label, '2111010021-计算机网络[04]');
      expect(sunday.day, first.first + 13);
      expect(sunday.change, '原教室 旧楼');
      expect(term.values.skip(2).expand((w) => w.items), isEmpty);
      expect(AccountWeek.semester(input([]), first).length, 1);
      data['termClasses'] = [
        {...slot, 'SKZC': '1-3'},
      ];
      expect(() => AccountWeek.semester(data, first), throwsFormatException);
    },
  );

  test(
    'course matching keeps sections separate and refuses ambiguous matches',
    () {
      final scheduled = AccountWeek.parse(
        input([
          slot,
          {...slot, 'KXH': ''},
        ]),
      );
      final catalog = CourseBook(
        courses: const [
          LmsCourse(id: '2', name: '2111010021-计算机网络[02]'),
          LmsCourse(id: '4', name: '2111010021-计算机网络[04]'),
        ],
      );
      expect(scheduled.items.first.resolve(catalog)?.id, '4');
      expect(scheduled.items.last.resolve(catalog), isNull);
    },
  );

  test('task source, identity, precise time and restrictions are independent of local state', () {
    final due = DateTime.utc(2026, 11, 18, 23);
    final book = CourseBook(
      courses: [
        LmsCourse(
          id: '4',
          name: '网络',
          homeworks: [
            LmsWork(
              id: '7',
              title: '小测',
              due: due,
              closed: false,
              description: '要求',
            ),
            LmsWork(
              id: '8',
              title: '已提前关闭',
              due: DateTime.utc(2027),
              closed: true,
            ),
            LmsWork(
              id: '9',
              title: '受限',
              due: due,
              restricted: true,
              description: '隐藏内容',
            ),
          ],
        ),
      ],
    );
    const pending = {
      'id': 7,
      'course_id': 4,
      'title': '小测',
      'end_time': '2026-11-18T15:00:00Z',
      'is_locked': false,
    };
    final list = assignments(
      book,
      [
        pending,
        {...pending, 'type': 'exam'},
        {...pending, 'course_id': 5},
        {...pending, 'id': 9, 'title': '受限'},
      ].map(PendingTask.fromJson).toList(),
    );
    expect(list.length, 5);
    final next = DateTime.utc(2026, 11, 19);
    expect(list.singleWhere((i) => i.title == '已提前关闭').open(next), isFalse);
    expect(list.singleWhere((i) => i.quiz).open(next), isFalse);
    final hw = list.singleWhere((i) => i.key == 'homework/4/7');
    expect(hw.due, due);
    expect(hw.open(next), isTrue);
    expect(hw.description, '要求');
    expect(list.singleWhere((i) => i.locked).description, isEmpty);
    for (final variation in [
      {...pending, 'is_locked': true},
      {...pending, 'title': '另一个名称'},
      {...pending, 'end_time': '2026-11-19T15:00:00Z'},
    ]) {
      expect(
        assignments(book, [
          PendingTask.fromJson(variation),
        ]).singleWhere((r) => r.key == hw.key).description,
        isEmpty,
      );
    }
  });

  test('changes ignore reordering and past events, distinguish room, move, added and cancelled', () {
    final first = AccountWeek.parse(input([slot]));
    final day = first.first;
    final old = {day: first};
    Map<String, String> compare(List<Object> rows, {int offset = 0}) =>
        timetableChanges(old, {
          day: AccountWeek.parse(input(rows)),
        }, day + offset);
    expect(compare([slot]), isEmpty);
    expect(
      compare([
        {...slot, 'JASMC': '48教 201'},
      ]).values.single,
      contains('教室由'),
    );
    expect(
      compare([
        {...slot, 'SKXQ': 5},
      ]).values.single,
      contains('调至'),
    );
    expect(
      compare([
        slot,
        {...slot, 'SKXQ': 1},
      ]).values.single,
      contains('新增'),
    );
    expect(compare([]).values.single, contains('取消'));
    expect(compare([], offset: 4), isEmpty);
    expect(timetableChanges({}, old, day), isEmpty);
    const exam = {'KCM': '网络', 'KSRQ': '2026-09-09', 'ZWH': '1'};
    final a = ExamSchedule.fromJson({
      'exams': [exam],
      'pendingExams': [],
    });
    final b = ExamSchedule.fromJson({
      'pendingExams': [],
      'exams': [
        {...exam, 'ZWH': '2'},
      ],
    });
    expect(examChanges(a, b, day).values.single, contains('考试变更'));
    expect(examChanges(a, b, day + 3), isEmpty);
    expect(examChanges(a, a, day), isEmpty);
  });
}
