import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/time/beijing.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';

const _invalid = FormatException('畅课数据无效');
String _id(Object? value) {
  if ((value is! String && value is! int) ||
      !RegExp(r'^[1-9]\d{0,19}$').hasMatch('$value')) {
    throw _invalid;
  }
  return '$value';
}

class Bulletin {
  const Bulletin._(
    this.title,
    this.body,
    this.published,
    this.files,
    this.courseId,
    this.course,
  );
  final String title, body;
  final DateTime published;
  final String? courseId;
  final String course;
  final List<LmsFile> files;
}

/// One server page. Hidden or withdrawn announcements can make the visible
/// list shorter, so only use the validated page count to offer navigation.
class BulletinPage {
  const BulletinPage._(this.page, this.pages, this.items);
  final int page, pages;
  final List<Bulletin> items;

  factory BulletinPage.parse(
    Json data, {
    required bool platform,
    required int page,
  }) {
    final pages = data['pages'];
    final rows = requireRows(data['bulletins']);
    if (data['scope'] != (platform ? 'platform' : 'term') ||
        data['page'] != page ||
        page < 1 ||
        pages is! int ||
        pages < 0 ||
        pages > 10000 ||
        rows.length > 10 ||
        (pages == 0 ? page != 1 || rows.isNotEmpty : page > pages)) {
      throw _invalid;
    }
    final seen = <String>{};
    final result = <Bulletin>[];
    for (final row in rows) {
      final title = field(row['title']);
      final time = schoolTimestamp(row['published']);
      final course = field(row['course_name']);
      if (title.isEmpty ||
          time == null ||
          !seen.add(_id(row['id'])) ||
          (platform
              ? row['course_id'] != null || course.isNotEmpty
              : course.isEmpty)) {
        throw _invalid;
      }
      result.add(
        Bulletin._(
          title,
          field(row['content']),
          time,
          List.unmodifiable(requireRows(row['uploads']).map(LmsFile.fromJson)),
          platform ? null : _id(row['course_id']),
          course,
        ),
      );
    }
    return BulletinPage._(page, pages, List.unmodifiable(result));
  }
}

enum LearningType {
  homework('作业'),
  exam('测验'),
  courseware('教材'),
  bulletin('公告'),
  interaction('互动');

  const LearningType(this.label);
  final String label;
}

typedef ActivityCount = ({LearningType type, int completed, int total});

class LearningProgress {
  const LearningProgress._(this.percent, this.activities);
  final double percent;
  final List<ActivityCount> activities;

  factory LearningProgress.parse(Json data, String courseId) {
    final value = data['percent'];
    if (_id(data['course_id']) != courseId ||
        value is! num ||
        !value.isFinite ||
        value < 0 ||
        value > 100) {
      throw _invalid;
    }
    final counts = <ActivityCount>[];
    final seen = <LearningType>{};
    for (final row in requireRows(data['activities'])) {
      final type = LearningType.values
          .where((t) => t.name == row['type'])
          .firstOrNull;
      final done = row['completed'], total = row['total'];
      if (type == null ||
          !seen.add(type) ||
          done is! int ||
          done < 0 ||
          total is! int ||
          total < 0) {
        throw _invalid;
      }
      // The portal may count extra work even when no work was required.
      if (done > 0 || total > 0) {
        counts.add((type: type, completed: done, total: total));
      }
    }
    return LearningProgress._(value.toDouble(), List.unmodifiable(counts));
  }
}
