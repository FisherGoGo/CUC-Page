import 'package:cuc_page/features/academic/application/group_explorer.dart';
import 'package:cuc_page/features/academic/domain/audit_snapshot.dart';

import 'package:flutter/foundation.dart';

final class StudyController extends ChangeNotifier {
  StudyController({bool courses = false, String? courseId})
    : _courses = courses || courseId != null,
      _courseId = courseId;
  bool _courses;
  String? _courseId;
  bool get courses => _courses;
  String? get courseId => _courseId;

  GroupExplorer? _groups;
  GroupExplorer groupsFor(AuditSnapshot snapshot) {
    final groups = _groups;
    if (groups != null && identical(groups.data, snapshot)) return groups;
    return _groups = GroupExplorer(snapshot);
  }

  void setCourses(bool value) {
    _courses = value;
    _courseId = null;
    notifyListeners();
  }

  void selectCourse(String? id) {
    _courses = true;
    _courseId = id;
    notifyListeners();
  }
}
