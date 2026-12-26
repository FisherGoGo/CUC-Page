import 'dart:convert';

import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/data/retained_rows.dart';
import 'package:cuc_page/core/storage/cache_frame.dart';
import 'package:cuc_page/core/sync/contracts.dart';

/// At most one distinct, previously complete version per part. The primary
/// snapshot is never aged out by this policy. No history survives sign-out.
final class CacheHistory {
  static const retention = historyRetention;
  static const maxBytesPerPart = 512 * 1024;
  final _entries = <CampusPart, SavedPart>{};

  static bool _eligible(SavedPart item, DateTime instant) {
    final age = instant.toUtc().difference(item.at);
    if (age.isNegative ||
        age > retention ||
        item.body.length > maxBytesPerPart) {
      return false;
    }
    return item.body.length * 3 <= maxBytesPerPart ||
        utf8.encode(item.body).length <= maxBytesPerPart;
  }

  /// The app has one encrypted profile. Never join distinct terms or plans
  /// inside that profile, even when a course ID is reused.
  static bool sameScope(CampusPart part, Json a, Json b) {
    Object? id(Object? row, String key) => row is Json ? row[key] : null;
    String? semester(Json data) {
      final courses = data['courses'];
      if (courses is! List || courses.isEmpty) return null;
      final terms = {
        for (final row in courses) field(id(id(row, 'semester'), 'id')),
      };
      return terms.length == 1 && terms.single.isNotEmpty ? terms.single : null;
    }

    bool coursesMatch() {
      final term = semester(a);
      if (term == null || term != semester(b)) return false;
      final names = <String, String>{};
      for (final row in b['courses'] as List) {
        final warnings = id(row, 'warnings');
        if (warnings is List &&
            warnings.any(
              (v) =>
                  v is String &&
                  RegExp(r'(ACCESS_DENIED|COURSE_MISMATCH|STUDENT_MISMATCH)$')
                      .hasMatch(v),
            )) {
          return false;
        }
        names[field(id(row, 'id'))] = field(id(row, 'name'));
      }
      return (a['courses'] as List).every(
        (row) => names[field(id(row, 'id'))] == field(id(row, 'name')),
      );
    }

    bool sameId(Object? left, Object? right) =>
        field(left).isNotEmpty && field(left) == field(right);
    Object? term(Json data) =>
        data['term'] is Json ? id(data['term'], 'id') : data['term'];
    return switch (part) {
      CampusPart.timetable =>
        sameId(id(a['calendar'], 'XQKSRQ'), id(b['calendar'], 'XQKSRQ')) &&
            id(a['term'], 'id') == id(b['term'], 'id'),
      CampusPart.exams => sameId(term(a), term(b)),
      CampusPart.audit =>
        sameId(a['plan'], b['plan']) &&
            a['year'] == b['year'] &&
            sameId(term(a), term(b)),
      CampusPart.courses => coursesMatch(),
      CampusPart.tasks => true,
    };
  }

  /// A previous course copy is for schedule recovery only. Do not retain
  /// assignment bodies or attachments if visibility changes on a later read.
  static SavedPart _forHistory(CampusPart part, SavedPart old) {
    if (part != CampusPart.courses) return old;
    final value = old.value;
    return SavedPart(old.at, {
      'schema': value['schema'],
      'courses': [
        for (final row in requireRows(value['courses']))
          {
            ...row,
            'resources': null,
            if (row['homeworks'] is List)
              'homeworks': [
                for (final work in requireRows(row['homeworks']))
                  {
                    ...work,
                    'description': null,
                    'uploads': [],
                    'restricted': true,
                  },
              ],
          },
      ],
    });
  }

  void record(
    CampusPart part,
    SavedPart? old,
    SavedPart next, {
    required bool wasComplete,
  }) {
    if (old == null) return;
    if (!sameScope(part, old.value, next.value)) {
      _entries.remove(part);
      return;
    }
    final prior = _entries[part];
    if (prior != null && prior.body == next.body) _entries.remove(part);
    if (!wasComplete || old.body == next.body) return;
    _entries.remove(part);
    final candidate = _forHistory(part, old);
    if (_eligible(candidate, next.at)) _entries[part] = candidate;
  }

  SavedPart? restore(
    CampusPart part,
    SavedPart? old,
    SavedPart? current,
    DateTime now,
  ) {
    if (old == null || !_eligible(old, now)) return null;
    if (current != null &&
        (old.at.isAfter(current.at) ||
            !sameScope(part, old.value, current.value))) {
      return null;
    }
    try {
      final clean = _forHistory(part, old);
      if (current != null) _entries[part] = clean;
      return clean;
    } on FormatException {
      return null;
    }
  }

  Map<CampusPart, SavedPart> at(DateTime now) {
    _entries.removeWhere((_, item) => !_eligible(item, now));
    return Map.unmodifiable(_entries);
  }

  void forget(CampusPart part) => _entries.remove(part);

  void clear() => _entries.clear();
}
