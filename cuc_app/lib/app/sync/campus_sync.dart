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
import 'package:cuc_page/features/exams/domain/exam_schedule.dart';
import 'package:cuc_page/features/schedule/domain/account_week.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:cuc_page/features/tasks/domain/pending_task.dart';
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
      _clock = clock ?? DateTime.now,
      previewTime = null;

  CampusSync.preview(
    DateTime instant,
    Map<CampusPart, Json> sample, {
    Set<String> handled = const {},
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
    final bridge = _bridge;
    if (bridge == null ||
        page < 1 ||
        !current.nodes.contains(node) ||
        node.code == null ||
        busy ||
        current != audit ||
        _disposed) {
      throw SyncIssue.unavailable;
    }
    final run = _run;
    _status.phase = '正在查询组内课程';
    _emit();
    try {
      if (!_current(run)) throw SyncIssue.cancelled;
      await bridge.connect(CampusSite.academic, LoginMode.silent);
      if (!_current(run)) throw SyncIssue.cancelled;
      final data = await bridge.group(current.plan, node.code!, page);
      if (!_current(run)) throw SyncIssue.cancelled;
      if (data['group'] != node.name) throw SyncIssue.plan;
      if (data['pageNumber'] != null && data['pageNumber'] != page) {
        throw SyncIssue.incomplete;
      }
      return GroupCourses.fromJson(data);
    } on SyncIssue catch (issue) {
      if (_current(run) && issue == SyncIssue.rateLimited) {
        _policy.limit(CampusSite.academic, _clock());
      }
      rethrow;
    } finally {
      if (_current(run)) {
        await bridge.hide();
        if (_current(run)) {
          _status.phase = null;
          _emit();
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
