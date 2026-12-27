import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/time/calendar.dart';

String roomDate(int day) => date(day).toIso8601String().substring(0, 10);

typedef RoomSlot = ({int start, int end});

extension RoomSlotLabel on RoomSlot {
  String get label => '${time(start)}–${time(end)}';
}

class Classroom {
  const Classroom._(this.name, this.building, this.seats, this.available);
  final String name, building;
  final int? seats;
  final List<RoomSlot> available;
}

class ClassroomDay {
  const ClassroomDay._(this.day, this.rooms, this.slots);
  final int day;
  final List<Classroom> rooms;
  final List<RoomSlot> slots;

  List<String> get buildings => rooms.map((r) => r.building).toSet().toList();

  /// Every selected period must be offered by the same room. Unknown capacity
  /// does not qualify as a particular number of seats.
  List<Classroom> matches({
    String? building,
    int minimum = 0,
    Set<RoomSlot> periods = const {},
    int after = 0,
  }) {
    return rooms
        .where(
          (r) =>
              (building == null || r.building == building) &&
              (r.seats ?? 0) >= minimum &&
              r.available.any((s) => s.end > after) &&
              periods.every((s) => s.end > after && r.available.contains(s)),
        )
        .toList();
  }

  factory ClassroomDay.parse(Json raw, int day) {
    const bad = FormatException('教室或时段无效');
    if (raw['date'] != roomDate(day)) throw bad;
    final rooms = <Classroom>[];
    final entries = <String>{};
    final all = <RoomSlot>{};
    for (final group in requireRows(raw['groups'])) {
      final title = field(group['group']);
      if (title.isEmpty || !entries.add(title)) throw bad;
      final building = title.contains('立德楼')
          ? '立德楼'
          : title.contains('博学楼')
          ? '博学楼'
          : title;
      final span = group['times'];
      if (span is! List || span.isEmpty) throw bad;
      final slots = <RoomSlot>[];
      for (final pair in span) {
        if (pair is! List ||
            pair.length != 2 ||
            pair[0] is! int ||
            pair[1] is! int) {
          throw bad;
        }
        final s = pair[0] as int, e = pair[1] as int;
        if (s < 0 ||
            s >= e ||
            e > 1440 ||
            slots.isNotEmpty && s < slots.last.end) {
          throw bad;
        }
        slots.add((start: s, end: e));
      }
      all.addAll(slots);
      final rows = requireRows(group['rooms']);
      if (rows.isEmpty) throw bad;
      for (final row in rows) {
        final name = field(row['name']),
            seats = row['seats'],
            indices = row['available'];
        if (name.isEmpty ||
            seats != null && (seats is! int || seats < 0) ||
            indices is! List) {
          throw bad;
        }
        final available = <RoomSlot>[];
        for (final index in indices) {
          if (index is! int ||
              index < 0 ||
              index >= slots.length ||
              available.contains(slots[index])) {
            throw bad;
          }
          available.add(slots[index]);
        }
        rooms.add(
          Classroom._(
            name,
            building,
            seats as int?,
            List.unmodifiable(available),
          ),
        );
      }
    }
    if (rooms.isEmpty) throw bad;
    final times = all.toList()..sort((a, b) => a.start.compareTo(b.start));
    return ClassroomDay._(
      day,
      List.unmodifiable(rooms),
      List.unmodifiable(times),
    );
  }
}
