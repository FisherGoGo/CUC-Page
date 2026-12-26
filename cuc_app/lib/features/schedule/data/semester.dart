import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/sync/dataset.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/schedule/domain/timetable_changes.dart';

enum TermCoverage { complete, weekOnly, invalid, retained, partialChanges }

/// The resolved week is authoritative. Semester rows only fill other weeks.
final class Semester {
  Semester._(this.current, Map<int, AccountWeek> weeks, this.coverage)
    : weeks = Map.unmodifiable(weeks),
      calendar = List.unmodifiable(weeks.values);
  final AccountWeek current;
  final Map<int, AccountWeek> weeks;
  final List<AccountWeek> calendar;
  final TermCoverage coverage;
  int get start => current.first - 7 * (current.week - 1);

  static Projection<Semester> project(Json raw, ReadContext<Semester> context) {
    final previous = context.previous;
    final saved = context.saved;
    final today = context.today;
    final current = AccountWeek.parse(raw);
    Object? id(Json? data) {
      final term = data?['term'];
      return term is Json ? term['id'] : term;
    }

    final sameTerm =
        previous != null &&
        id(saved) == id(raw) &&
        previous.start == current.first - 7 * (current.week - 1);
    Map<int, AccountWeek> next;
    var coverage = TermCoverage.complete;
    try {
      next = AccountWeek.semester(raw, current);
      if (hasWarnings(raw)) {
        coverage = next.length == 1
            ? TermCoverage.weekOnly
            : (raw['warnings'] as List).contains('TERM_CACHED')
            ? TermCoverage.retained
            : TermCoverage.partialChanges;
      }
    } on FormatException {
      next = {current.first: current};
      coverage = TermCoverage.invalid;
    }

    Json? override;
    if (sameTerm &&
        next.length == 1 &&
        previous.weeks.length > 1 &&
        saved?['termClasses'] is List &&
        raw['calendar']['ZZC'].toString() ==
            saved?['calendar']['ZZC'].toString()) {
      override = {
        ...raw,
        'termClasses': saved!['termClasses'],
        'termChanges': saved['termChanges'],
        'warnings': ['TERM_CACHED'],
      };
      // Re-expand rather than layering resolved weeks. A restart must yield
      // the same schedule, even if the authoritative week has changed.
      next = AccountWeek.semester(override, current);
      coverage = TermCoverage.retained;
    }

    final reliable = coverage == TermCoverage.complete;
    final compare =
        sameTerm && reliable && previous.coverage == TermCoverage.complete;
    return Projection(
      Semester._(current, next, coverage),
      cacheOverride: override,
      partial: !reliable,
      changes: compare
          ? timetableChanges(previous.weeks, next, today)
          : const {},
      resetAlerts: previous != null && !sameTerm,
    );
  }
}
