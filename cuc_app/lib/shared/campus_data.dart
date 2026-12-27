import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/academic/domain/audit_snapshot.dart';
import 'package:cuc_page/features/academic/domain/group_courses.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/features/courses/domain/course_updates.dart';
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/services/domain/campus_card.dart';
import 'package:cuc_page/features/services/domain/classrooms.dart';
import 'package:cuc_page/features/services/domain/labs.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/domain/pending_task.dart';
import 'package:cuc_page/features/tasks/domain/verified_task.dart';
import 'package:flutter/foundation.dart';

/// Typed view of the current account. Screens cannot reset credentials,
/// run a native reader, replace the cache, or access an unparsed response.
abstract interface class CampusData implements Listenable {
  DateTime get now;
  AccountWeek? get week;
  List<AccountWeek> get calendar;
  AccountWeek? weekAt(int day);
  CourseBook? get book;
  AuditSnapshot? get audit;
  List<PendingTask>? get tasks;
  ExamSchedule? get exams;
  List<Assignment> get work;
  Set<String> get handled;
  Map<String, String> get alerts;
  Map<CampusPart, SyncIssue> get issues;
  bool get busy;
  bool get canQueryGroups;
  bool get canUseLms;
  bool get preview;
  Future<ClassroomDay> classrooms(int day);
  Future<LabDirectory> labs(String keyword, {LabDirectory? previous});
  Future<CardBalance> balance();
  Future<CardTransactions> transactions({
    CardPeriod period = CardPeriod.week,
    bool complete = false,
  });
  Future<void> openService(SchoolService service, {Laboratory? lab});
  Future<BulletinPage> bulletins({required bool platform, required int page});
  Future<LearningProgress> learning(LmsCourse course);
  Future<VerifiedTask> checkTask(Assignment task);
  Future<void> openActivity(String courseId, String activityId);
  Future<void> mark(String key);
  Future<void> dismissAlerts();
  Future<GroupCourses> group(AuditSnapshot current, AuditNode node, int page);
}

extension CampusTime on CampusData {
  int get today => dayIndex(now);
  int get minute {
    final instant = now;
    return instant.hour * 60 + instant.minute;
  }

  List<LmsCourse> get catalog => book?.courses ?? const [];
}
