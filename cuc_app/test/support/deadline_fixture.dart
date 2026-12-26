import 'package:cuc_page/app/sync/campus_sync.dart';

/// Fictional dates, deliberately long Chinese titles, two similar deadlines
/// and a New Year boundary for narrow list and detail checks.
const longTaskTitle = '数字视频技术期末项目实验报告与演示视频';
CampusSync deadlineFixture() =>
    CampusSync.preview(DateTime.utc(2026, 12, 22, 9), {
      CampusPart.tasks: {'courseTasks': []},
      CampusPart.courses: {
        'schema': 'cuc-courses/1',
        'courses': [
          {
            'id': 1,
            'name': '2111030305-数字视频技术[02]',
            'homeworks': [
              for (final (id, title, at) in [
                (1, longTaskTitle, '2026-12-29T23:59'),
                (2, '分组提交剪辑工程与素材清单', '2026-12-31T12:00'),
                (3, '个人课程总结', '2026-12-31T18:30'),
                (4, '期末项目归档', '2027-01-02T08:05'),
              ])
                {'id': id, 'title': title, 'deadline': at, 'is_closed': false},
            ],
          },
        ],
      },
    });
