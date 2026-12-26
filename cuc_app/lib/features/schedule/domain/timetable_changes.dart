import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/lesson_label.dart';

/// Compare only fully loaded matching weeks. Remove identical rows first so
/// repeated classes of the same subject do not generate false moves.
Map<String, String> timetableChanges(
  Map<int, AccountWeek> old,
  Map<int, AccountWeek> next,
  int today,
) {
  final result = <String, String>{};
  for (final first in next.keys) {
    if (!old.containsKey(first) || first + 6 < today) continue;
    final before = old[first]!.items.where((l) => l.day >= today).toList();
    final after = next[first]!.items.where((l) => l.day >= today).toList();
    bool slot(AccountLesson a, AccountLesson b) =>
        a.keyName == b.keyName &&
        a.day == b.day &&
        a.start == b.start &&
        a.end == b.end;
    for (final l in after.toList()) {
      final i = before.indexWhere((p) => slot(l, p) && l.room == p.room);
      if (i != -1) {
        before.removeAt(i);
        after.remove(l);
      }
    }
    for (final l in after) {
      int i = before.indexWhere((p) => slot(l, p));
      if (i < 0 &&
          before.where((p) => l.keyName == p.keyName).length == 1 &&
          after.where((p) => l.keyName == p.keyName).length == 1) {
        i = before.indexWhere((p) => l.keyName == p.keyName);
      }
      final previous = i < 0 ? null : before.removeAt(i);
      final detail = previous == null
          ? '新增  ${l.hours}  ${l.room}'
          : slot(l, previous)
          ? '教室由 ${previous.room} 调至 ${l.room}'
          : '由 ${fullDay(previous.day)} ${previous.hours} 调至 ${l.hours} ${l.room}';
      result[l.eventKey] = '${fullDay(l.day)}  ${l.name}\n$detail';
    }
    for (final l in before) {
      result[l.eventKey] = '${fullDay(l.day)}  ${l.name}\n原 ${l.hours} 的排课已取消';
    }
  }
  return result;
}
