import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/features/services/domain/classrooms.dart';
import 'package:flutter/foundation.dart';

/// Navigation history retains filters only. Service responses and card
/// visibility are deliberately confined to the detail widgets.
final class ServicesController extends ChangeNotifier {
  ServicesController({this.selected, int? day, RoomSlot? gap})
    : rooms = RoomSelection(startDay: day, gap: gap);
  SchoolService? selected;
  final RoomSelection rooms;

  void select(SchoolService? next) {
    if (selected == next) return;
    selected = next;
    notifyListeners();
  }
}

/// Explicit filters survive a refresh, a date change or a return from a
/// linked page. A suggested class break applies only to its original day.
final class RoomSelection {
  RoomSelection({int? startDay, this.gap}) : day = startDay, _gapDay = startDay;

  final int? _gapDay;
  final RoomSlot? gap;
  int? day;
  int minimum = 0;
  String? building;
  Set<RoomSlot>? _periods;

  RoomSlot? get suggested => _periods == null && day == _gapDay ? gap : null;

  Set<RoomSlot> periodsFor(List<RoomSlot> slots, int after) {
    final window = suggested;
    if (window == null) return _periods ?? const {};
    return {
      for (final s in slots)
        if (s.start >= window.start && s.end <= window.end && s.end > after) s,
    };
  }

  void apply(int seats, Set<RoomSlot> periods) {
    minimum = seats;
    _periods = Set.unmodifiable(periods);
  }

  void reset() {
    apply(0, const {});
    building = null;
  }
}
