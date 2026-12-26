import 'package:cuc_page/core/data/json.dart';

final class GroupCourse {
  GroupCourse._(Json row)
    : title = field(row['KCM'], '未命名课程'),
      code = field(row['KCH']),
      term = field(row['XNXQDM_DISPLAY']),
      credits = field(row['XF']),
      status = field(row['status']);
  final String title, code, term, credits, status;
}

final class GroupCourses {
  const GroupCourses._(this.courses, this.total);
  final List<GroupCourse> courses;
  final int? total;

  factory GroupCourses.fromJson(Json data) {
    final total = data['total'];
    final courses = requireRows(data['courses']).map(GroupCourse._);
    return GroupCourses._(
      List.unmodifiable(courses),
      total is int && total >= 0 ? total : null,
    );
  }

  bool hasNextPage(int received) =>
      courses.isNotEmpty &&
      (total == null ? courses.length == 10 : received < total!);
}
