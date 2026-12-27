import 'package:cuc_page/features/schedule/domain/account_week.dart';

/// Inclusive, one-based periods. A collision is one tappable region opening
/// the day list. This also covers nested and chained overlaps.
class WeekSlot {
  WeekSlot._(AccountLesson lesson)
    : first = lesson.firstPeriod,
      _last = lesson.lastPeriod,
      _items = [lesson];
  final int first;
  int _last;
  int get last => _last;
  final List<AccountLesson> _items;
  List<AccountLesson> get items => List.unmodifiable(_items);
  AccountLesson get lesson => _items.first;
  int get count => _items.length;
  int get day => lesson.day;

  static List<WeekSlot> group(AccountWeek week) {
    final slots = <WeekSlot>[];
    // AccountWeek has already sorted the data by day and starting period.
    for (final l in week.items) {
      final current = slots.lastOrNull;
      if (current == null ||
          current.day != l.day ||
          l.firstPeriod > current.last) {
        slots.add(WeekSlot._(l));
      } else {
        current._items.add(l);
        if (l.lastPeriod > current.last) current._last = l.lastPeriod;
      }
    }
    return List.unmodifiable(slots);
  }
}
