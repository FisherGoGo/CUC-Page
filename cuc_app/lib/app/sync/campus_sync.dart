import 'dart:async';

import 'package:cuc_page/app/sync/campus_repository.dart';
import 'package:cuc_page/app/sync/refresh_run.dart';
import 'package:cuc_page/app/sync/sync_status.dart';
import 'package:cuc_page/core/platform/campus_bridge.dart';
import 'package:cuc_page/core/platform/web_campus_bridge.dart';
import 'package:cuc_page/core/storage/campus_cache.dart';
import 'package:cuc_page/core/sync/account_session.dart';
import 'package:cuc_page/core/sync/device_sessions.dart';
import 'package:cuc_page/core/sync/refresh_policy.dart';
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
import 'package:cuc_page/shared/campus_data.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

export 'package:cuc_page/core/sync/contracts.dart';

/// Account lifecycle and public commands. A preview has no platform handle.
/// Neither the widgets nor platform bridge own decoded campus data.
final class CampusSync extends ChangeNotifier
    implements CampusData, AccountSession {
  CampusSync({CampusBridge? bridge, DateTime Function()? clock})
    : _bridge = bridge ?? WebCampusBridge(),
      _bulletinSamples = const {},
      _progressSamples = const {},
      _services = null,
      _clock = clock ?? DateTime.now,
      previewTime = null;

  CampusSync.preview(
    DateTime instant,
    Map<CampusPart, Json> sample, {
    Set<String> handled = const {},
    this._bulletinSamples = const {},
    this._progressSamples = const {},
    this._services,
    Map<CampusPart, SyncIssue> issues = const {},
  }) : _bridge = null,
       _clock = DateTime.now,
       previewTime = instant {
    for (final e in sample.entries) {
      _data.accept(e.key, e.value, instant, instant);
    }
    for (final key in handled) {
      _data.toggle(key);
    }
    issues.forEach(_data.fail);
  }

  final CampusBridge? _bridge;
  final Map<bool, Json> _bulletinSamples;
  final Map<String, Json> _progressSamples;
  final Json Function(Map<String, Object>)? _services;
  final DateTime Function() _clock;
  final DateTime? previewTime;
  final _data = CampusRepository();
  final _policy = RefreshPolicy();
  late final _status = SyncStatus(_data);
  late final _cache = _bridge == null ? null : CampusCache(_bridge);
  late final _sessions = _bridge == null ? null : DeviceSessions(_bridge);

  @override
  DateTime get now =>
      previewTime ?? _clock().toUtc().add(const Duration(hours: 8));
  @override
  AccountWeek? get week => _data.semester?.current;
  Map<int, AccountWeek> get weeks => _data.semester?.weeks ?? const {};
  @override
  List<AccountWeek> get calendar => _data.semester?.calendar ?? const [];
  @override
  AccountWeek? weekAt(int day) => weeks[monday(day)];
  @override
  CourseBook? get book => _data.book;
  @override
  AuditSnapshot? get audit => _data.audit;
  @override
  List<PendingTask>? get tasks => _data.tasks;
  @override
  ExamSchedule? get exams => _data.exams;
  @override
  List<Assignment> get work => _data.work;
  @override
  Set<String> get handled => _data.handled;
  @override
  Map<String, String> get alerts => _data.alerts;
  @override
  Map<CampusPart, DateTime> get updated => _data.updated;
  @override
  Map<CampusPart, SyncIssue> get issues => _data.issues;
  @override
  Set<CampusPart> get cached => _data.cached;
  @override
  Set<CampusPart> get recovered => _data.recovered;
  bool get hasData => _data.hasData;
  @override
  bool get busy => _status.busy;
  @override
  bool get canQueryGroups => _bridge != null;
  @override
  bool get canUseLms => _bridge != null && !_disposed && !clearing && hasData;
  @override
  bool get preview => previewTime != null;
  @override
  bool get restoring => _status.restoring;
  @override
  bool get clearing => _status.clearing;
  @override
  bool get clearFailed => _status.clearFailed;
  @override
  bool get needsAttention => _status.needsAttention;
  @override
  bool get needsLogin => _status.needsLogin;
  String? get notice => _status.notice;
  @override
  String? get sessionNote => _status.sessionNote(_sessions?.status);
  @override
  String get statusText => _status.statusText;
  @override
  String? issueLabel(CampusPart part) => _status.issueLabel(part);
  @override
  int get weekCount => weeks.length;

  DateTime? _lastAttempt;
  DateTime? get lastAttempt => _lastAttempt;
  int _run = 0;
  bool _fresh = false, _disposed = false;

  bool _current(int run) => !_disposed && _run == run;
  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  Future<void> mark(String key) async {
    if (_disposed || clearing || !hasData) return;
    _data.toggle(key);
    _emit();
    await _persist();
  }

  @override
  Future<void> dismissAlerts() async {
    if (_disposed || clearing || !hasData) return;
    _data.dismissAlerts();
    _emit();
    await _persist();
  }

  Future<bool> _persist() async {
    final cache = _cache;
    if (_disposed || !hasData || cache == null) return false;
    try {
      final saved = await cache.write(() => _data.snapshot(instant: _clock()));
      if (saved && _status.notice == SyncIssue.storage.label) {
        _status.notice = null;
        _emit();
      }
      return saved;
    } on SyncIssue catch (issue) {
      _status.notice = issue.label;
      _emit();
      return false;
    }
  }

  @override
  Future<GroupCourses> group(
    AuditSnapshot current,
    AuditNode node,
    int page,
  ) async {
    if (page < 1 ||
        !current.nodes.contains(node) ||
        node.code == null ||
        current != audit) {
      throw SyncIssue.unavailable;
    }
    final data = await _query(
      CampusSite.academic,
      '正在查询组内课程',
      (bridge) => bridge.group(current.plan, node.code!, page),
    );
    if (data['group'] != node.name) throw SyncIssue.plan;
    if (data['pageNumber'] != null && data['pageNumber'] != page) {
      throw SyncIssue.incomplete;
    }
    return GroupCourses.fromJson(data);
  }

  static final _id = RegExp(r'^[1-9]\d{0,19}$');

  Future<T> _lookup<T>(ServiceQuery query, T Function(Json) parse) async {
    if (_disposed || clearing || !hasData || clearFailed) {
      throw SyncIssue.unavailable;
    }
    final run = _run;
    final raw =
        _services?.call(query.options) ??
        await _query(
          query.service,
          '正在查询${query.service.label}',
          (bridge) => bridge.lookup(query),
        );
    if (!_current(run)) throw SyncIssue.cancelled;
    try {
      return parse(raw);
    } on FormatException {
      throw SyncIssue.incomplete;
    }
  }

  @override
  Future<ClassroomDay> classrooms(int day) async {
    if (day < today) throw SyncIssue.wrongDay;
    return _lookup(
      ServiceQuery.rooms(roomDate(day)),
      (row) => ClassroomDay.parse(row, day),
    );
  }

  @override
  Future<LabDirectory> labs(String keyword, {LabDirectory? previous}) async {
    if (keyword.length > 60 || previous?.more == false) throw SyncIssue.stale;
    return _lookup(
      ServiceQuery.labs(keyword.trim(), previous?.items.length ?? 0),
      (row) => LabDirectory.parse(row, previous: previous),
    );
  }

  @override
  Future<CardBalance> balance() =>
      _lookup(const ServiceQuery.balance(), CardBalance.parse);

  @override
  Future<CardTransactions> transactions({
    CardPeriod period = CardPeriod.week,
    bool complete = false,
  }) => _lookup(
    ServiceQuery.transactions(days: period.days, complete: complete),
    (row) => CardTransactions.parse(row, period: period),
  );

  @override
  Future<void> openService(SchoolService service, {Laboratory? lab}) async {
    final bridge = _bridge;
    if (bridge == null || _disposed || clearing || !hasData || clearFailed) {
      throw SyncIssue.unavailable;
    }
    if (lab != null &&
        (service != SchoolService.labs ||
            !RegExp(r'^[0-9]{1,20}$').hasMatch(lab.id))) {
      throw SyncIssue.permission;
    }
    await bridge.openService(service, labId: lab?.id);
  }

  @override
  Future<BulletinPage> bulletins({
    required bool platform,
    required int page,
  }) async {
    if (page < 1 || page > 10000 || _disposed || clearing || !hasData) {
      throw SyncIssue.unavailable;
    }
    final data =
        _bulletinSamples[platform] ??
        await _query(
          CampusSite.lms,
          platform ? '正在查询平台公告' : '正在查询课程公告',
          (bridge) => bridge.bulletins(platform: platform, page: page),
        );
    try {
      return BulletinPage.parse(data, platform: platform, page: page);
    } on FormatException {
      throw SyncIssue.incomplete;
    }
  }

  @override
  Future<LearningProgress> learning(LmsCourse course) async {
    if (!catalog.contains(course) ||
        !_id.hasMatch(course.id) ||
        _disposed ||
        clearing) {
      throw SyncIssue.unavailable;
    }
    final data =
        _progressSamples[course.id] ??
        await _query(
          CampusSite.lms,
          '正在查询学习进度',
          (bridge) => bridge.learning(course.id),
        );
    if (!catalog.contains(course)) throw SyncIssue.cancelled;
    try {
      return LearningProgress.parse(data, course.id);
    } on FormatException {
      throw SyncIssue.incomplete;
    }
  }

  @override
  Future<VerifiedTask> checkTask(Assignment task) async {
    final id = task.activityId;
    if (!canUseLms ||
        !work.contains(task) ||
        !task.pending ||
        task.locked ||
        id == null ||
        !_id.hasMatch(id) ||
        !_id.hasMatch(task.courseId)) {
      throw SyncIssue.unavailable;
    }
    final data = await _query(
      CampusSite.lms,
      '正在核对畅课任务',
      (bridge) => bridge.taskDetail(task.courseId, id, quiz: task.quiz),
    );
    if (!work.contains(task)) throw SyncIssue.cancelled;
    try {
      return VerifiedTask.read(task, data);
    } on FormatException {
      throw SyncIssue.incomplete;
    }
  }

  @override
  Future<void> openActivity(String courseId, String activityId) async {
    final bridge = _bridge;
    if (!canUseLms ||
        bridge == null ||
        !_id.hasMatch(courseId) ||
        !_id.hasMatch(activityId)) {
      throw SyncIssue.unavailable;
    }
    final resource = catalog.any(
      (c) =>
          c.id == courseId &&
          c.resources?.any((f) => f.activityId == activityId) == true,
    );
    final homework = work.any(
      (item) =>
          item.courseId == courseId &&
          item.activityId == activityId &&
          !item.locked &&
          !item.quiz,
    );
    if (!resource && !homework) throw SyncIssue.permission;
    await bridge.openActivity(courseId, activityId);
  }

  /// All interactive lookups share the sync WebView, site cooldown and
  /// sign-out boundary. No result or login page survives a cancelled run.
  Future<Json> _query(
    CampusOrigin site,
    String label,
    Future<Json> Function(CampusBridge bridge) read,
  ) async {
    final bridge = _bridge;
    if (bridge == null || busy || _disposed || clearFailed) {
      throw SyncIssue.unavailable;
    }
    if (_policy.paused(site, _clock())) throw SyncIssue.rateLimited;
    final run = _run;
    _status.phase = label;
    _emit();
    try {
      if (!_current(run)) throw SyncIssue.cancelled;
      if (site is CampusSite) await bridge.connect(site, LoginMode.silent);
      if (!_current(run)) throw SyncIssue.cancelled;
      final data = await read(bridge);
      if (!_current(run)) throw SyncIssue.cancelled;
      return data;
    } on SyncIssue catch (issue) {
      if (_current(run) && issue == SyncIssue.rateLimited) {
        _policy.limit(site, _clock());
      }
      rethrow;
    } finally {
      if (_current(run)) {
        try {
          await bridge.hide();
        } finally {
          if (_current(run)) {
            _status.phase = null;
            _emit();
          }
        }
      }
    }
  }

  Future<void> restore() async {
    final cache = _cache;
    if (cache == null || busy || _disposed || hasData || clearFailed) return;
    final run = ++_run;
    _status.restoring = true;
    _emit();
    try {
      final frame = await cache.read();
      if (!_current(run) || frame == null) return;
      _data.restore(frame, now, instant: _clock());
    } on PlatformException catch (error) {
      if (!_current(run)) return;
      _status.clearFailed =
          error.code == 'clear_failed' || error.code == 'clear_pending';
      _status.notice = clearFailed
          ? SyncIssue.clear.label
          : '无法读取本机数据，请确认只打开了一个客户端';
    } catch (_) {
      if (_current(run)) _status.notice = '本机缓存无法读取，请重新登录';
    } finally {
      if (_current(run)) {
        _status.restoring = false;
        _emit();
        if (hasData && _current(run)) {
          unawaited(
            _sync(
              LoginMode.silent,
              null,
              restoreSession: true,
              automatic: true,
            ),
          );
        }
      }
    }
  }

  @override
  Future<void> refresh({CampusSite? only}) => _sync(LoginMode.silent, only);

  @override
  Future<void> refreshPart(CampusPart part) =>
      _sync(LoginMode.silent, part.site, selected: part);

  /// Foreground sync has its own cooldown so a failed site cannot be
  /// hammered by rapid application switches. The refresh button stays live.
  Future<void> refreshDue() async {
    if (!hasData) return;
    final last = _lastAttempt;
    if (last != null) {
      final elapsed = _clock().difference(last);
      if (!elapsed.isNegative && elapsed < const Duration(minutes: 1)) return;
    }
    await _sync(LoginMode.silent, null, automatic: true);
  }

  @override
  Future<void> signIn({required bool wechat}) async {
    if (_bridge == null || busy || hasData || clearFailed || _disposed) return;
    if (!_fresh) await _reset(preparing: true);
    if (!_fresh || busy || _disposed) return;
    _fresh = false;
    await _sync(wechat ? LoginMode.wechat : LoginMode.school, null);
  }

  Future<void> _sync(
    LoginMode mode,
    CampusSite? only, {
    bool restoreSession = false,
    bool automatic = false,
    CampusPart? selected,
  }) async {
    final bridge = _bridge;
    if (bridge == null || busy || clearFailed || _disposed) return;
    final instant = _clock();
    final parts = selected != null
        ? {selected}
        : _policy.plan(
            now: instant,
            updated: updated,
            issues: issues,
            automatic: automatic,
            only: only,
          );
    if (parts.isEmpty && !restoreSession) return;
    final run = ++_run;
    _status.notice = null;
    if (parts.isNotEmpty) _lastAttempt = instant;
    final queue = RefreshRun(
      reader: bridge,
      policy: _policy,
      data: _data,
      sessions: _sessions!,
      status: _status,
      current: () => _current(run),
      notify: _emit,
      persist: _persist,
      utcNow: _clock,
    );
    try {
      await queue.execute(mode, parts, restoreSession: restoreSession);
    } catch (error) {
      if (_current(run)) {
        _status.notice = error is SyncIssue
            ? error.label
            : SyncIssue.network.label;
      }
    } finally {
      if (_current(run)) {
        if (parts.isNotEmpty) await bridge.hide();
        if (_current(run) && mode != LoginMode.silent && !hasData) {
          final reason =
              notice ??
              (issues.isEmpty
                  ? SyncIssue.incomplete.label
                  : issues.values.first.label);
          await _reset(preparing: true);
          if (!clearFailed && !_disposed && _fresh) {
            _status.notice = reason;
            _emit();
          }
        } else if (_current(run)) {
          _status.phase = null;
          _emit();
        }
      }
    }
  }

  @override
  Future<void> signOut() => _reset(preparing: false);

  Future<void> _reset({required bool preparing}) async {
    final bridge = _bridge;
    if (bridge == null || clearing || _disposed) return;
    final run = ++_run;
    bridge.cancel();
    _cache?.invalidate();
    _sessions?.clear();
    _policy.clear();
    _data.clear();
    _fresh = false;
    _lastAttempt = null;
    _status
      ..clearing = true
      ..preparing = preparing
      ..phase = null
      ..restoring = false
      ..notice = null;
    _emit();
    try {
      await bridge.clear();
      _fresh = true;
      _status.clearFailed = false;
    } catch (_) {
      _status.clearFailed = true;
      _status.notice = SyncIssue.clear.label;
    } finally {
      if (_current(run)) {
        _status.clearing = false;
        _status.preparing = false;
        _emit();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    ++_run;
    _cache?.invalidate();
    _sessions?.clear();
    _bridge?.cancel();
    super.dispose();
  }
}
