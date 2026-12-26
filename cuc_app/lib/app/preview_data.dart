/// Fictional local fixtures only. Does not read the user's cache or invoke a site.
library;

import 'package:cuc_page/app/sync/campus_sync.dart';
import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/time/calendar.dart' show cucPeriods, time;

CampusSync previewSession() {
  const titles = [
    '2111010021-计算机网络[04]',
    '2111030325-自然语言理解与生成[01]',
    '2111030144-计算机图形学[02]',
    '2111030305-数字视频技术[02]',
    '2111030151-数字图像处理[02]',
    '2111030295-操作系统[01]',
  ];
  const rooms = [
    '48教 301',
    '1教 305',
    '综教 108',
    '实验楼 402',
    '综合楼 103',
    '48教 203',
  ];
  Json lesson(
    int i,
    int weekday,
    int period, {
    String mask = '1111111111111111100',
  }) => {
    'KCM': titles[i],
    'SKXQ': weekday,
    'KSJC': period,
    'JSJC': period + 1,
    'SKZC': mask,
    'JASMC': rooms[i],
    'JXBID': 'sample-$i',
    'SKJS': '示例教师',
  };
  final schedule = [
    lesson(5, 1, 1),
    lesson(2, 1, 7),
    lesson(3, 2, 3),
    lesson(0, 3, 3),
    lesson(2, 3, 7),
    lesson(5, 4, 5),
    lesson(3, 4, 9),
    lesson(3, 5, 1),
    lesson(4, 6, 3, mask: '0000000000010000000'),
  ];
  Json group(
    String title,
    num got,
    num need, [
    List<int> children = const [],
  ]) => {
    'KZM': title,
    'YQXF': need,
    'WCXF': got,
    'SFTG': got >= need ? '1' : '0',
    'childIndexes': children,
    if (children.isEmpty) 'rule': {'XDYQ': '本组要求修满 $need 学分。'},
  };
  return CampusSync.preview(
    DateTime.utc(2026, 11, 18, 9, 52),
    {
      CampusPart.timetable: {
        'week': 11,
        'calendar': {'XQKSRQ': '2026-09-07', 'ZZC': 19, 'ZJXZC': 17},
        'periods': [
          for (final (i, p) in cucPeriods.indexed)
            {'DM': i + 1, 'KSSJ': time(p.start), 'JSSJ': time(p.end)},
        ],
        'classes': schedule.where((r) => r['SKZC'][10] == '1').toList(),
        'termClasses': schedule,
        'changes': [
          {
            'JXBID': 'sample-0',
            'XSKXQ': 3,
            'XKSJC': 3,
            'XJSJC': 4,
            'XSKZC': '0000000000100000000',
            'JASMC': '48教 305',
            'XJASMC': '48教 301',
          },
        ],
      },
      CampusPart.exams: {
        'exams': [
          {
            'KCM': '操作系统',
            'KSRQ': '2026-11-24',
            'KSSJMS': '09:00 – 11:00',
            'JASMC': '48教 203',
            'ZWH': '16',
          },
        ],
        'pendingExams': [],
      },
      CampusPart.audit: {
        'schema': 'cuc-audit/1',
        'year': '2024',
        'plan': '2024级数字媒体技术主修培养方案',
        'term': '2026-2027-1',
        'planType': '主修',
        'needed': 169.5,
        'earned': 124,
        'remaining': 45.5,
        'enrolled': 21,
        'roots': [0, 1, 2, 3],
        'groups': [
          group('专业教育类', 66, 110.5, [4, 5]),
          group('实践与创新创业类', 8, 9, [6, 7]),
          group('通识选修类', 15, 15),
          group('通识基础类', 35, 35),
          group('专业核心课程组', 46, 70),
          group('专业选修课程组', 20, 40.5),
          group('专业实践', 6, 6),
          group('创新创业实践', 2, 3),
        ],
      },
      CampusPart.tasks: {
        'courseTasks': [
          {
            'id': 4,
            'course_id': 3,
            'title': '随堂测验',
            'type': 'exam',
            'is_locked': false,
            'end_time': '2026-11-22T20:00:00+08:00',
          },
        ],
      },
      CampusPart.courses: {
        'schema': 'cuc-courses/1',
        'courses': [
          for (final (i, name) in titles.indexed)
            {
              'id': i + 1,
              'name': name,
              'course_code': 'EX-${i + 1}',
              'semester': {'real_name': '2026 秋季学期'},
              'instructors': ['示例教师'],
              'homeworks': [
                if (i == 3)
                  {
                    'id': 1,
                    'title': '分镜脚本',
                    'deadline': '2026-11-18T23:59:00+08:00',
                    'is_closed': false,
                    'description': '以「校园的一天」为主题，设计一段 60–90 秒的短片。分镜不少于 12 个，注明景别、机位、运镜和时长。\n\n提交格式为 PDF。',
                  },
                if (i == 0)
                  {
                    'id': 2,
                    'title': '网络实验报告',
                    'deadline': '2026-11-19T18:00:00+08:00',
                    'is_closed': false,
                    'description': '说明实验步骤，附上过程截图和结论。',
                  },
                if (i == 1)
                  {
                    'id': 3,
                    'title': '模型分析',
                    'deadline': '2026-11-20T21:00:00+08:00',
                    'is_closed': false,
                  },
                if (i == 5)
                  {
                    'id': 5,
                    'title': '进程调度实验',
                    'deadline': '2026-11-24T12:00:00+08:00',
                    'is_closed': false,
                  },
                if (i == 0)
                  {
                    'id': 6,
                    'title': '网络层练习',
                    'deadline': '2026-11-11T18:00:00+08:00',
                    'is_closed': true,
                  },
              ],
              'attendance': [
                for (int k = 1; k <= 8; k++)
                  {
                    'student_status': 'on_call',
                    'rollcall_status': 'finished',
                    'rollcall_time': DateTime.utc(
                      2026,
                      11,
                      18 - 7 * k,
                      2,
                      10,
                    ).toIso8601String(),
                  },
              ],
              'grading': [
                {'name': '平时作业', 'percentage': 30},
                {'name': '期中考试', 'percentage': 20},
                {'name': '期末考试', 'percentage': 50},
              ],
            },
        ],
      },
    },
    handled: const {'homework/6/5'},
  );
}
