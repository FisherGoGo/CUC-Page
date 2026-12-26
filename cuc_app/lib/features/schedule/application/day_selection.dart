import 'package:cuc_page/shared/campus_data.dart';
import 'package:flutter/foundation.dart';

/// A null day follows the clock across midnight. A picked day is pinned
/// only while its week is available in this account's calendar.
abstract class DaySelection extends ChangeNotifier {
  DaySelection({int? day}) : _chosen = day;
  int? _chosen;
  bool get followsClock => _chosen == null;

  int activeDay(CampusData data) {
    final day = _chosen;
    return day != null && data.weekAt(day) != null ? day : fallback(data);
  }

  int fallback(CampusData data) => data.today;

  void selectDay(CampusData data, int day) {
    if (data.weekAt(day) == null && day != data.today) return;
    pin(data, day);
    onDayChanged();
    notifyListeners();
  }

  @protected
  void pin(CampusData data, int day) =>
      _chosen = day == data.today ? null : day;

  void shift(CampusData data, int days) =>
      selectDay(data, activeDay(data) + days);
  @protected
  void onDayChanged();
}
