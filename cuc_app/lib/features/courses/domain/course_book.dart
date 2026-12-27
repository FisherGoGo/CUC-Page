import 'dart:convert';

import 'package:cuc_page/core/data/retained_rows.dart';
import 'package:cuc_page/core/time/beijing.dart' show schoolTimestamp;

typedef _Row = Map<String, dynamic>;
String _str(dynamic value) => value is String ? value.trim() : '';
String _id(dynamic value) {
  if (value is! String && value is! int ||
      !RegExp(r'^[1-9]\d*$').hasMatch('$value')) {
    throw const FormatException('编号无效');
  }
  return value.toString();
}

String _label(dynamic value) {
  final label = _str(value);
  if (label.isEmpty) throw const FormatException('缺少名称');
  return label;
}

bool? _flag(dynamic value) => value is bool ? value : null;

DateTime? _date(dynamic raw) {
  if (raw == null || raw == '') return null;
  final d = schoolTimestamp(raw);
  if (d == null) throw const FormatException('日期格式无效');
  // Store Beijing civil components consistently on devices in every time zone.
  return d;
}

List<T>? _rows<T>(dynamic src, T Function(_Row row) from) {
  if (src == null) return null;
  if (src is! List || src.any((item) => item is! _Row)) {
    throw const FormatException('列表无效');
  }
  return List.unmodifiable(src.cast<_Row>().map(from));
}

/// The selected course list contains no login material, raw response object
/// or download URL.
class CourseBook {
  final List<LmsCourse> courses;
  const CourseBook({required this.courses});

  factory CourseBook.parse(List<int> utf8Bytes) {
    if (utf8Bytes.length > 8 * 1024 * 1024) throw const FormatException('文件过大');
    final json = jsonDecode(utf8.decode(utf8Bytes));
    return CourseBook.fromJson(json);
  }

  factory CourseBook.fromJson(Object? json, {bool allowEmpty = false}) {
    if (json is! _Row || json['schema'] != 'cuc-courses/1') {
      throw const FormatException('课程文件版本不匹配');
    }
    final courses = _rows(json['courses'], LmsCourse.fromJson);
    if (courses == null ||
        !allowEmpty && courses.isEmpty ||
        courses.map((c) => c.id).toSet().length != courses.length) {
      throw const FormatException('缺少课程或课程重复');
    }
    return CourseBook(courses: List.unmodifiable(courses));
  }
}

class LmsCourse {
  final String id, name, term, code, teacher;
  final List<LmsFile>? resources;
  final List<LmsWork>? homeworks;
  final List<RollCall>? attendance;
  final List<ScoreGroup>? grading;
  final DateTime? attendanceCachedAt, gradingCachedAt;
  const LmsCourse({
    required this.id,
    required this.name,
    this.term = '',
    this.code = '',
    this.teacher = '',
    this.resources,
    this.homeworks,
    this.attendance,
    this.grading,
    this.attendanceCachedAt,
    this.gradingCachedAt,
  });

  factory LmsCourse.fromJson(Map<String, dynamic> row) {
    final s = row['semester'];
    final instructors = row['instructors'];
    final label = s is _Row ? _str(s['real_name']) : '';
    return LmsCourse(
      id: _id(row['id']),
      name: _label(row['name']),
      code: _str(row['course_code']),
      term: label.isNotEmpty
          ? label
          : s is _Row
          ? _str(s['name'])
          : '',
      teacher: instructors is List
          ? instructors.whereType<String>().join('、')
          : '',
      resources: _rows(row['resources'], LmsFile.fromJson),
      homeworks: _rows(row['homeworks'], LmsWork.fromJson),
      attendance: _rows(row['attendance'], RollCall.fromJson),
      grading: _rows(row['grading'], ScoreGroup.fromJson),
      attendanceCachedAt: retainedAt(row, 'attendance'),
      gradingCachedAt: retainedAt(row, 'grading'),
    );
  }
}

class LmsFile {
  final String id, name, section, activity;
  final String? activityId;
  final int? size;
  final bool? downloadable;
  const LmsFile({
    required this.id,
    required this.name,
    this.section = '',
    this.activity = '',
    this.activityId,
    this.size,
    this.downloadable,
  });
  factory LmsFile.fromJson(Map<String, dynamic> row) {
    final size = int.tryParse('${row['size']}');
    return LmsFile(
      id: _id(row['id']),
      name: _label(row['name']),
      section: _str(row['section']),
      activity: _str(row['activity_title']),
      activityId: row['activity_id'] == null ? null : _id(row['activity_id']),
      size: size != null && size >= 0 ? size : null,
      downloadable: _flag(row['allow_download']),
    );
  }
}

class LmsWork {
  final String id, title, description;
  final DateTime? due;
  final bool? closed, byGroup;
  final bool restricted;
  final bool filesUnavailable;
  final List<LmsFile> files;
  const LmsWork({
    required this.id,
    required this.title,
    this.description = '',
    this.due,
    this.closed,
    this.byGroup,
    this.restricted = false,
    this.filesUnavailable = false,
    this.files = const [],
  });
  factory LmsWork.fromJson(Map<String, dynamic> row) {
    final restricted = row['restricted'] == true || row['is_started'] == false;
    return LmsWork(
      id: _id(row['id']),
      title: _label(row['title']),
      description: restricted ? '' : _str(row['description']),
      due: _date(row['deadline'] ?? row['end_time']),
      closed: _flag(row['is_closed']),
      byGroup: _flag(row['submit_by_group']),
      restricted: restricted,
      filesUnavailable:
          !restricted && row.containsKey('uploads') && row['uploads'] == null,
      files: restricted
          ? const []
          : _rows(row['uploads'], LmsFile.fromJson) ?? const [],
    );
  }
}

class RollCall {
  final String title, status;
  final DateTime? time;
  const RollCall({required this.title, required this.status, this.time});
  factory RollCall.fromJson(Map<String, dynamic> row) {
    final title = _str(row['title']);
    final state = _str(row['student_status']);
    final status = switch (state) {
      'on_call' => '已到',
      'absent' => '缺勤',
      'late' => '迟到',
      'leave' => '请假',
      '' => '待核对',
      _ => state,
    };
    return RollCall(
      title: title.isEmpty ? '点名记录' : title,
      time: _date(row['rollcall_time']),
      status: row['rollcall_status'] == 'finished' ? status : '待核对',
    );
  }
}

class ScoreGroup {
  final String name;
  final double? percent;
  const ScoreGroup({required this.name, this.percent});
  factory ScoreGroup.fromJson(Map<String, dynamic> row) {
    final n = double.tryParse('${row['percentage']}');
    return ScoreGroup(
      name: _label(row['name']),
      percent: n != null && n.isFinite && n >= 0 && n <= 100 ? n : null,
    );
  }
}
