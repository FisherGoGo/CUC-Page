import 'package:cuc_page/features/schedule/application/day_selection.dart';

final class TodayController extends DaySelection {
  bool _processed = false;
  bool get processed => _processed;
  bool showFinished = false;
  bool showAllWork = false;
  void toggleFinished() {
    showFinished = !showFinished;
    notifyListeners();
  }

  void toggleWork() {
    showAllWork = !showAllWork;
    notifyListeners();
  }

  void setProcessed(bool value) {
    _processed = value;
    notifyListeners();
  }

  @override
  void onDayChanged() {
    _processed = false;
    showFinished = false;
    showAllWork = false;
  }
}
