import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/core/time/calendar.dart';

/// Automatic refresh windows. Explicit site refresh and sign-in always
/// bypass freshness checks. Compare absolute timestamps, never display labels.
final class RefreshPolicy {
  static const rateLimitPause = Duration(minutes: 5);
  final _limited = <CampusOrigin, DateTime>{};
  void limit(CampusOrigin site, DateTime at) => _limited[site] = at;
  void clear() => _limited.clear();

  bool paused(CampusOrigin site, DateTime now) {
    final last = _limited[site];
    if (last == null) return false;
    final elapsed = now.difference(last);
    return !elapsed.isNegative && elapsed < rateLimitPause;
  }

  Duration freshness(CampusPart part) => switch (part) {
    CampusPart.tasks => const Duration(minutes: 5),
    CampusPart.timetable => const Duration(minutes: 10),
    CampusPart.exams || CampusPart.courses => const Duration(minutes: 30),
    CampusPart.audit => const Duration(hours: 6),
  };

  bool due(CampusPart part, DateTime? saved, DateTime now) {
    if (saved == null || saved.isAfter(now)) return true;
    if (now.difference(saved) >= freshness(part)) return true;
    // At Beijing midnight the current week, deadlines and term can change.
    int schoolDay(DateTime at) =>
        dayIndex(at.toUtc().add(const Duration(hours: 8)));
    return schoolDay(saved) != schoolDay(now);
  }

  Set<CampusPart> plan({
    required DateTime now,
    required Map<CampusPart, DateTime> updated,
    required Map<CampusPart, SyncIssue> issues,
    required bool automatic,
    CampusSite? only,
  }) => {
    for (final part in CampusPart.values)
      if ((only == null || part.site == only) &&
          (!automatic ||
              (!paused(part.site, now) &&
                  (issues.containsKey(part) || due(part, updated[part], now)))))
        part,
  };
}
