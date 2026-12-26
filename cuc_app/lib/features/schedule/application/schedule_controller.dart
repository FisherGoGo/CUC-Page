import 'package:cuc_page/features/schedule/application/day_selection.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';
import 'package:cuc_page/shared/campus_data.dart';

final class ScheduleController extends DaySelection {
  ScheduleController({int? day, this._exams = false, AccountLesson? lesson})
    : _lessonKey = lesson?.eventKey,
      super(day: lesson?.day ?? day);

  bool _exams;
  bool _weekend = false, _hideLesson = false;
  String? _lessonKey;

  bool get exams => _exams;
  bool get showWeekend => _weekend;
  bool get pickedLesson => _lessonKey != null;
  void setExams(bool value) {
    _exams = value;
    notifyListeners();
  }

  void toggleWeekend() {
    _weekend = !_weekend;
    notifyListeners();
  }

  @override
  int fallback(CampusData data) {
    final today = data.today;
    if (data.weekAt(today) != null) return today;
    return data.week?.items.firstOrNull?.day ?? data.week?.first ?? today;
  }

  @override
  void onDayChanged() {
    _lessonKey = null;
    _hideLesson = false;
  }

  void selectLesson(CampusData data, AccountLesson lesson) {
    if (data.weekAt(lesson.day) == null) return;
    pin(data, lesson.day);
    _hideLesson = false;
    _lessonKey = lesson.eventKey;
    notifyListeners();
  }

  void closeLesson() {
    _lessonKey = null;
    _hideLesson = true;
    notifyListeners();
  }

  AccountLesson? selected(CampusData data, AccountWeek week) {
    if (_hideLesson) return null;
    final day = activeDay(data);
    final direct = week.items
        .where((l) => l.eventKey == _lessonKey)
        .firstOrNull;
    final items = week.items.where((l) => l.day == day);
    return direct ??
        items
            .where((l) => day != data.today || l.end > data.minute)
            .firstOrNull ??
        items.firstOrNull;
  }
}
