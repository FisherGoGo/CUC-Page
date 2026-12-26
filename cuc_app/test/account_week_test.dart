import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final axis = [
    for (final (i, p) in cucPeriods.indexed)
      {'DM': '${i + 1}', 'KSSJ': time(p.start), 'JSSJ': time(p.end)},
  ];
  const course = {
    'KCM': '示例课',
    'SKXQ': '6',
    'KSJC': '9',
    'JSJC': '12',
    'JASMC': '示例地点',
  };
  const calendar = {'ZZC': 19, 'XQKSRQ': '2026-09-07 00:00:00'};
  final data = <String, dynamic>{
    'week': 16,
    'calendar': calendar,
    'periods': axis.reversed.toList(),
    'classes': [
      course,
      {...course, 'SKXQ': 2, 'KSJC': 1, 'JSJC': 4},
    ],
  };
  test(
    'weekly records map by DM, preserve repeated subjects and sort across days',
    () {
      final parsed = AccountWeek.parse(data);
      expect(date(parsed.first), DateTime.utc(2026, 12, 21));
      expect(parsed.items.length, 2);
      final first = parsed.items.first, last = parsed.items.last;
      expect(first.keyName, last.keyName);
      expect(first.eventKey, isNot(last.eventKey));
      expect((first.start, first.end), (480, 720));
      expect(date(last.day), DateTime.utc(2026, 12, 26));
      expect((last.start, last.end), (1080, 1310));
      expect(last.room, '示例地点');
      expect(
        AccountWeek.parse({...data, 'week': 19, 'classes': []}).items,
        isEmpty,
      );
    },
  );
  test(
    'missing, duplicate or changed bell times never fall back to the sample',
    () {
      for (final periods in [
        axis.skip(1).toList(),
        [...axis, axis.first],
        [
          {...axis.first, 'KSSJ': '08:10'},
          ...axis.skip(1),
        ],
      ]) {
        expect(
          () => AccountWeek.parse({...data, 'periods': periods}),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'term records or invalid calendar/lesson values fail before rendering',
    () {
      for (final change in <Map<String, dynamic>>[
        {'week': null},
        {'week': 0},
        {'week': 20},
        {
          'calendar': {...calendar, 'XQKSRQ': '2026-09-08'},
        },
        {
          'classes': [
            {...course, 'SKXQ': '8'},
          ],
        },
        {
          'classes': [
            {...course, 'JSJC': '8'},
          ],
        },
        {
          'classes': [
            {...course, 'KCM': null},
          ],
        },
      ]) {
        expect(
          () => AccountWeek.parse({...data, ...change}),
          throwsFormatException,
        );
      }
    },
  );
}
