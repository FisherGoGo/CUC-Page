import 'package:cuc_page/features/academic/application/group_explorer.dart';
import 'package:cuc_page/features/academic/domain/audit_snapshot.dart';

import 'package:flutter/foundation.dart';

enum StudyTab { courses, bulletins, progress }

final class StudyController extends ChangeNotifier {
  StudyController({bool courses = true, String? courseId})
    : _tab = courses || courseId != null ? StudyTab.courses : StudyTab.progress,
      _courseId = courseId;
  StudyTab _tab;
  String? _courseId;
  StudyTab get tab => _tab;
  bool get courses => _tab == StudyTab.courses;
  String? get courseId => _courseId;

  GroupExplorer? _groups;
  GroupExplorer groupsFor(
    AuditSnapshot snapshot, {
    bool initialIncomplete = false,
  }) {
    final groups = _groups;
    if (groups != null && identical(groups.data, snapshot)) return groups;
    return _groups = GroupExplorer(snapshot)..incomplete = initialIncomplete;
  }

  void setCourses(bool value) =>
      select(value ? StudyTab.courses : StudyTab.progress);

  void select(StudyTab next) {
    _tab = next;
    _courseId = null;
    notifyListeners();
  }

  void selectCourse(String? id) {
    _tab = StudyTab.courses;
    _courseId = id;
    notifyListeners();
  }
}
