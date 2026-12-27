import 'package:cuc_page/app/preview_data.dart';
import 'package:cuc_page/app/sync/campus_sync.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/search/application/campus_search.dart';
import 'package:cuc_page/features/today/application/day_agenda.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:flutter_test/flutter_test.dart';

CampusSync _day({
  bool deadline = false,
  bool exam = false,
  DateTime? now,
  int? followingDay,
}) => CampusSync.preview(now ?? DateTime.utc(2026, 11, 18, 8, 15), {
  CampusPart.timetable: {
    'week': 1,
    'calendar': {'XQKSRQ': '2026-11-16', 'ZZC': 2},
    'periods': [
      for (final (i, p) in cucPeriods.indexed)
        {'DM': i + 1, 'KSSJ': time(p.start), 'JSSJ': time(p.end)},
    ],
    'classes': [
      for (final start in [1, 5])
        {
          'KCM': '课程 $start',
          'SKXQ': 3,
          'KSJC': start,
          'JSJC': start + 1,
          'JASMC': '创作教室',
        },
    ],
    if (followingDay != null)
      'termClasses': [
        for (final start in [7, 1])
          {
            'KCM': '下周课程',
            'SKXQ': followingDay,
            'KSJC': start,
            'JSJC': start + 1,
            'SKZC': '01',
          },
      ],
  },
  CampusPart.tasks: {
    'courseTasks': [
      if (deadline)
        {
          'id': 1,
          'course_id': 11,
          'title': '实验记录',
          'type': 'homework',
          'end_time': '2026-11-18T12:15:00+08:00',
        },
    ],
  },
  CampusPart.exams: {
    'exams': [
      if (exam) {'KCM': '笔试', 'KSRQ': '2026-11-18', 'KSSJMS': '11:00 – 12:00'},
    ],
    'pendingExams': [
      {'KCM': '口试'},
    ],
  },
});

void main() {
  test('agenda combines three data sources before inferring free periods', () {
    final empty = _day();
    final work = _day(deadline: true);
    final exam = _day(exam: true);
    final both = _day(deadline: true, exam: true);
    for (final data in [empty, work, exam, both]) {
      addTearDown(data.dispose);
    }
    DayAgenda agenda(CampusSync data) =>
        DayAgenda(data, data.today, processed: false);
    expect(agenda(empty).events.whereType<FreePeriod>().single.minutes, 220);
    expect(agenda(work).events.whereType<FreePeriod>(), isEmpty);
    expect(agenda(exam).events.whereType<FreePeriod>(), isEmpty);
    expect(agenda(both).events.map((event) => event.runtimeType), [
      ClassEvent,
      ExamEvent,
      DeadlineEvent,
      ClassEvent,
    ]);
    expect(agenda(both).upcoming, '正在上课 · 距下课 1 小时 35 分钟');
  });
  test('the remainder of a class break is usable until less than 45 minutes remain', () {
    Iterable<FreePeriod> gaps(int hour, int minute, {bool exam = false}) {
      final data = _day(
        now: DateTime.utc(2026, 11, 18, hour, minute),
        exam: exam,
      );
      addTearDown(data.dispose);
      return DayAgenda(
        data,
        data.today,
        processed: false,
      ).events.whereType<FreePeriod>();
    }

    final rest = gaps(10, 25).single;
    expect(rest.at, 625);
    expect(rest.minutes, 185);
    expect(gaps(11, 30, exam: true), isEmpty);
    expect(gaps(12, 10, exam: true).single.minutes, 80);
    expect(gaps(12, 45).single.minutes, 45);
    expect(gaps(12, 46), isEmpty);
    expect(gaps(13, 30), isEmpty);
    expect(gaps(20, 0), isEmpty);
  });
  test(
    'a free weekend shows the first lesson within seven known days only',
    () {
      final friday = DateTime.utc(2026, 11, 20, 19);
      final next = _day(now: friday, followingDay: 1);
      final lastDay = _day(now: friday, followingDay: 5);
      final tooFar = _day(now: friday, followingDay: 6);
      final missing = _day(now: friday);
      final teaching = _day(followingDay: 1);
      for (final d in [next, lastDay, tooFar, missing, teaching]) {
        addTearDown(d.dispose);
      }
      DayAgenda agenda(CampusSync d) => DayAgenda(d, d.today, processed: false);
      expect(agenda(next).following?.day, next.today + 3);
      expect(agenda(next).following?.start, 480);
      expect(agenda(lastDay).following?.day, lastDay.today + 7);
      expect(agenda(tooFar).following, isNull);
      expect(agenda(missing).following, isNull);
      expect(agenda(teaching).following, isNull);
      expect(
        DayAgenda(next, next.today + 1, processed: false).following,
        isNull,
      );
    },
  );
  test('search covers the entire semester and all pending exams', () {
    final data = previewSession(), small = _day();
    addTearDown(data.dispose);
    addTearDown(small.dispose);
    final search = CampusSearch(data);
    expect(search.find('  ').length, greaterThan(40));
    expect(search.find('课表').length, greaterThan(40));
    final first = search.find('计算机网络 301').first as LessonHit;
    expect(first.lesson.day, data.today);
    expect(
      (search.find('11/18 301').single as LessonHit).lesson.room,
      '48教 301',
    );
    expect(search.find('11/1 301'), isEmpty);
    expect(
      search.find('2111030144').whereType<CourseHit>().single.course.id,
      '3',
    );
    expect(search.find('11/24 进程').single, isA<TaskHit>());
    expect(search.find('操作系统').first, isA<ExamHit>());
    expect(search.find('  计算机网络   301 ').first, isA<LessonHit>());
    expect(search.find('网络 实验').single, isA<TaskHit>());
    expect(search.find('ex-3').single, isA<CourseHit>());
    expect(search.find('专业核心课程组').single, isA<GroupHit>());
    expect(search.find('关键词不存在'), isEmpty);
    expect(search.find('今天 课表'), hasLength(2));
    expect(
      search.find('明天 实验', category: SearchCategory.tasks).single,
      isA<TaskHit>(),
    );
    expect(search.find('明天 实验', category: SearchCategory.lessons), isNotEmpty);
    expect(search.find('下周 进程').single, isA<TaskHit>());
    expect(search.find('资料 子网').single, isA<MaterialHit>());
    expect(search.find('网络', category: SearchCategory.files), hasLength(3));
    expect(search.find('分镜表模板.docx').single, isA<TaskHit>());
    expect(search.find('课表', category: SearchCategory.tasks), isEmpty);
    expect(search.find('', category: SearchCategory.files), hasLength(3));
    expect(
      (CampusSearch(small).find('口试').single as ExamHit).exam.pending,
      isTrue,
    );
  });
}
