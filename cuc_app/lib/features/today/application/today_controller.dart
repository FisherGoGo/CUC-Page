import 'package:cuc_page/features/schedule/application/day_selection.dart';

final class TodayController extends DaySelection {
  bool _showPast = false;
  bool _processed = false;
  bool get showPast => _showPast;
  bool get processed => _processed;

  void togglePast() {
    _showPast = !_showPast;
    notifyListeners();
  }

  void setProcessed(bool value) {
    _processed = value;
    notifyListeners();
  }

  @override
  void onDayChanged() => _showPast = false;
}
