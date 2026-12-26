import 'package:cuc_page/core/time/calendar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('calendar round-trips across the epoch, leap and year boundaries', () {
    expect(date(0), DateTime.utc(2026, 11, 18));
    for (int day = -1200; day <= 1200; day++) {
      expect(dayIndex(date(day)), day);
      expect(date(monday(day)).weekday, DateTime.monday);
      expect(monday(day), day - date(day).weekday + 1);
    }
    expect(dayName(dayIndex(DateTime.utc(2024, 2, 29))), '2月29日');
  });
  test('CUC undergraduate bells are unequal and span real breaks', () {
    expect(cucPeriods.map((e) => e.label), [
      '08:00 – 08:50',
      '09:00 – 09:50',
      '10:10 – 11:00',
      '11:10 – 12:00',
      '13:30 – 14:20',
      '14:20 – 15:10',
      '15:30 – 16:20',
      '16:20 – 17:00',
      '18:00 – 18:50',
      '19:00 – 19:50',
      '20:00 – 20:50',
      '21:00 – 21:50',
    ]);
    expect(periods.map((e) => e.label), [
      '08:00 – 09:50',
      '10:10 – 12:00',
      '13:30 – 15:10',
      '15:30 – 17:00',
      '18:00 – 19:50',
      '20:00 – 21:50',
    ]);
    expect(lessonTime(2, 4).label, '09:00 – 12:00');
    expect(lessonTime(8, 8).label, '16:20 – 17:00');
    expect(() => lessonTime(0, 1), throwsRangeError);
    expect(() => lessonTime(6, 5), throwsRangeError);
    expect(() => lessonTime(12, 13), throwsRangeError);
  });
}
