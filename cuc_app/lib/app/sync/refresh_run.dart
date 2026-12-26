import 'dart:async';

import 'package:cuc_page/app/sync/campus_repository.dart';
import 'package:cuc_page/app/sync/sync_status.dart';
import 'package:cuc_page/core/platform/campus_bridge.dart';
import 'package:cuc_page/core/sync/device_sessions.dart';
import 'package:cuc_page/core/sync/refresh_policy.dart';

/// One serialized pass over the shared WebView. A new run owns its own retry
/// budget and cannot commit after cancellation, even on a late native reply.
final class RefreshRun {
  RefreshRun({
    required this.reader,
    required this.data,
    required this.sessions,
    required this.policy,
    required this.status,
    required this.current,
    required this.notify,
    required this.persist,
    required this.utcNow,
  });
  final ReaderPort reader;
  final CampusRepository data;
  final DeviceSessions sessions;
  final RefreshPolicy policy;
  final SyncStatus status;
  final bool Function() current;
  final void Function() notify;
  final Future<bool> Function() persist;
  final DateTime Function() utcNow;

  Future<void> execute(
    LoginMode mode,
    Set<CampusPart> parts, {
    required bool restoreSession,
  }) async {
    if (restoreSession) {
      status.phase = '正在恢复本机登录';
      notify();
      if (current()) await sessions.restore();
    }
    for (final site in CampusSite.values) {
      if (!current()) return;
      final requests = parts.where((part) => part.site == site).toList();
      if (requests.isEmpty) continue;
      final initial = site == CampusSite.primary && mode != LoginMode.silent;
      await _site(site, initial ? mode : LoginMode.silent, requests);
      if (!current()) return;
      if (initial &&
          !data.hasData &&
          data.issues.isNotEmpty &&
          data.issues.values.every(
            (v) =>
                v == SyncIssue.login ||
                v == SyncIssue.network ||
                v == SyncIssue.rateLimited ||
                v == SyncIssue.timeout ||
                v == SyncIssue.unavailable,
          )) {
        status.notice = data.issues.values.first.label;
        break;
      }
    }
  }

  /// A site can expire independently. Re-enter only that site's official
  /// landing page once, then leave the rest of the cache untouched.
  Future<void> _site(
    CampusSite site,
    LoginMode mode,
    List<CampusPart> requests,
  ) async {
    var connected = false, retried = false, changed = false;
    final firstForSite = !data.updated.keys.any((part) => part.site == site);
    var checkpointed = false, newFailure = false;
    void fail(CampusPart part, SyncIssue issue) {
      if (!data.issues.containsKey(part) &&
          !policy.due(part, data.updated[part], utcNow())) {
        newFailure = true;
      }
      if (issue == SyncIssue.rateLimited) policy.limit(part.site, utcNow());
      data.fail(part, issue);
    }

    SyncIssue? blocked;
    for (final part in requests) {
      if (!current()) return;
      if (blocked != null) {
        fail(part, blocked);
        continue;
      }
      while (current()) {
        try {
          if (!connected) {
            status.phase = mode == LoginMode.wechat
                ? '请用微信扫码并确认'
                : mode == LoginMode.school
                ? '请在学校页面完成认证'
                : '正在连接${site.label}';
            notify();
            if (!current()) return;
            await reader.connect(site, mode);
            if (!current()) return;
            connected = true;
          }
          status.phase = '正在同步${part.label}';
          notify();
          if (!current()) return;
          final result = await reader.read(part);
          if (!current()) return;
          final instant = utcNow().toUtc();
          data.accept(
            part,
            result,
            instant,
            instant.add(const Duration(hours: 8)),
          );
          changed = true;
          notify();
          // A first login may be closed while the large audit/course lists
          // are still loading. Keep a recoverable checkpoint after one read.
          if (firstForSite && !checkpointed) {
            checkpointed = true;
            if (await persist()) {
              if (current()) await sessions.save(site);
              changed = false;
            }
          }
          break;
        } catch (error) {
          if (!current()) return;
          final issue = error is SyncIssue ? error : SyncIssue.incomplete;
          if (issue == SyncIssue.cancelled) rethrow;
          if (issue == SyncIssue.login &&
              !retried &&
              (connected || mode == LoginMode.silent)) {
            retried = true;
            connected = false;
            mode = LoginMode.reconnect;
            continue;
          }
          if (!connected ||
              issue == SyncIssue.login ||
              issue == SyncIssue.rateLimited) {
            blocked = issue;
          }
          fail(part, issue);
          break;
        }
      }
    }
    if (!current()) return;
    if (changed) {
      if (await persist() && blocked == null && current()) {
        await sessions.save(site);
      }
    } else if (newFailure) {
      // Mark a fresh record for retry on the next launch. An offline refresh
      // need not wait for unrelated local edits already queued on disk.
      unawaited(persist());
    }
  }
}
