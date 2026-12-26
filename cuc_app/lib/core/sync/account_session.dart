import 'package:cuc_page/core/sync/contracts.dart';
import 'package:flutter/foundation.dart';

/// Lifecycle actions available to login and settings views. No WebView,
/// cache path, cookies, account identifiers or campus records cross this API.
abstract interface class AccountSession implements Listenable {
  bool get busy;
  bool get restoring;
  bool get clearing;
  bool get clearFailed;
  bool get needsAttention;
  bool get needsLogin;
  int get weekCount;
  String? get sessionNote;
  String get statusText;
  String? issueLabel(CampusPart part);
  Set<CampusPart> get cached;
  Set<CampusPart> get recovered;
  Map<CampusPart, DateTime> get updated;
  Map<CampusPart, SyncIssue> get issues;
  Future<void> refresh({CampusSite? only});
  Future<void> refreshPart(CampusPart part);
  Future<void> signOut();
  Future<void> signIn({required bool wechat});
}
