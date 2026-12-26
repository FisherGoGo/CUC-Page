import 'dart:collection';

import 'package:cuc_page/app/sync/cache_history.dart';
import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/storage/cache_frame.dart';
import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/core/sync/dataset.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/academic/domain/audit_snapshot.dart';
import 'package:cuc_page/features/courses/data/course_projection.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/exams/data/exam_projection.dart';
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';
import 'package:cuc_page/features/schedule/data/semester.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/domain/pending_task.dart';

/// The composition point for the typed feature adapters. Both live reads and
/// cache restoration go through accept(), including all schema checks.
final class CampusRepository {
  final _semester = Dataset<Semester>(Semester.project);
  final _exams = Dataset<ExamSchedule>(projectExams);
  final _audit = Dataset<AuditSnapshot>(
    (raw, _) => Projection(AuditSnapshot.fromJson(raw)),
  );
  final _tasks = Dataset<List<PendingTask>>(
    (raw, _) => Projection(
      List.unmodifiable(
        requireRows(raw['courseTasks']).map(PendingTask.fromJson),
      ),
    ),
  );
  final _book = Dataset<CourseBook>(projectCourses);

  Dataset<Object> _dataset(CampusPart part) => switch (part) {
    CampusPart.timetable => _semester,
    CampusPart.exams => _exams,
    CampusPart.audit => _audit,
    CampusPart.tasks => _tasks,
    CampusPart.courses => _book,
  };

  Semester? get semester => _semester.value;
  CourseBook? get book => _book.value;
  AuditSnapshot? get audit => _audit.value;
  List<PendingTask>? get tasks => _tasks.value;
  ExamSchedule? get exams => _exams.value;
  List<Assignment>? _work;
  List<Assignment> get work => _work ??= assignments(book, tasks);

  final _history = CacheHistory();
  final _cached = <CampusPart>{};
  final _recovered = <CampusPart>{};
  final _partial = <CampusPart>{};
  late final cached = UnmodifiableSetView(_cached);
  late final recovered = UnmodifiableSetView(_recovered);
  final _handled = <String>{};
  final _alerts = <String, String>{};
  final _updated = <CampusPart, DateTime>{};
  final _issues = <CampusPart, SyncIssue>{};
  late final handled = UnmodifiableSetView(_handled);
  late final alerts = UnmodifiableMapView(_alerts);
  late final updated = UnmodifiableMapView(_updated);
  late final issues = UnmodifiableMapView(_issues);
  bool get hasData => _updated.isNotEmpty;

  void toggle(String key) {
    if (!_handled.remove(key)) _handled.add(key);
  }

  void dismissAlerts() => _alerts.clear();

  void fail(CampusPart part, SyncIssue issue) => _issues[part] = issue;

  void accept(
    CampusPart part,
    Json raw,
    DateTime at,
    DateTime now, {
    DateTime? instant,
  }) {
    final dataset = _dataset(part);
    final before = dataset.record;
    final next = dataset.accept(raw, at, dayIndex(now), instant: instant);
    _history.record(
      part,
      before,
      dataset.record!,
      wasComplete: !_partial.contains(part) && !_recovered.contains(part),
    );
    _cached.remove(part);
    _recovered.remove(part);
    if (part == CampusPart.tasks || part == CampusPart.courses) _work = null;
    if (next.resetAlerts) _alerts.clear();
    _alerts.addAll(next.changes);
    _updated[part] = at.toUtc();
    if (next.partial || hasWarnings(raw)) {
      _partial.add(part);
      _issues[part] = SyncIssue.partial;
    } else {
      _partial.remove(part);
      _issues.remove(part);
    }
  }

  void restore(CacheFrame frame, DateTime now, {DateTime? instant}) {
    _handled.addAll(frame.handled);
    _alerts.addAll(frame.alerts);
    for (final part in CampusPart.values) {
      final current = frame.records[part];
      final old = _history.restore(
        part,
        frame.previous[part],
        current,
        instant ?? now,
      );
      bool load(SavedPart? entry) {
        if (entry == null) return false;
        try {
          accept(part, entry.value, entry.at, now, instant: instant ?? now);
          _cached.add(part);
          return true;
        } on FormatException {
          return false;
        } on ArgumentError {
          return false;
        } on StateError {
          return false;
        } on TypeError {
          return false;
        }
      }

      if (load(current)) {
        if (frame.retry.contains(part) && !_issues.containsKey(part)) {
          fail(part, SyncIssue.incomplete);
        }
      } else if (load(old)) {
        _history.forget(part);
        _recovered.add(part);
        fail(part, SyncIssue.recovered);
      } else if (current != null ||
          frame.invalid.contains(part) ||
          old != null) {
        fail(part, SyncIssue.incomplete);
      }
    }
  }

  CacheFrame snapshot({DateTime? instant}) => CacheFrame(
    handled: handled,
    alerts: alerts,
    retry: {
      for (final part in issues.keys)
        if (_updated.containsKey(part)) part,
    },
    previous: _history.at(
      instant ??
          _updated.values.fold<DateTime>(
            DateTime.utc(1),
            (a, b) => a.isAfter(b) ? a : b,
          ),
    ),
    records: {
      for (final part in CampusPart.values) part: ?_dataset(part).record,
    },
  );

  void clear() {
    for (final part in CampusPart.values) {
      _dataset(part).clear();
    }
    _work = null;
    _history.clear();
    _cached.clear();
    _recovered.clear();
    _partial.clear();
    _handled.clear();
    _alerts.clear();
    _updated.clear();
    _issues.clear();
  }
}
