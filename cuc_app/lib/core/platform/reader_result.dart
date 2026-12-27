import 'dart:convert';
import 'dart:isolate';

import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/sync/contracts.dart';

/// Keep the worker closure independent of MethodChannel and the active session.
Future<Object?> _largeResponse(String raw) =>
    Isolate.run(() => jsonDecode(raw));

Future<Object?> decodeResponse(String raw) async {
  try {
    return raw.length >= 128 * 1024
        ? await _largeResponse(raw)
        : jsonDecode(raw);
  } on FormatException {
    throw SyncIssue.incomplete;
  }
}

/// Scripts return a single code. Never publish raw school error messages.
Json readerResult(Object? response) {
  if (response is! Json) throw SyncIssue.incomplete;
  if (response['value'] case final Json value) return value;
  throw switch (response['error']) {
    'CHECK_LOGIN' || 'EXPECTED_JSON' || 'WRONG_ORIGIN' => SyncIssue.login,
    'ACCESS_DENIED' => SyncIssue.permission,
    'APP_CONTEXT' => SyncIssue.module,
    'STUDENT_UNCONFIRMED' => SyncIssue.student,
    'MULTIPLE_PLANS' || 'NO_PLAN' => SyncIssue.plan,
    'NO_ACTIVE_TERM' => SyncIssue.semester,
    'HTTP_429' => SyncIssue.rateLimited,
    'PAGE_TIMEOUT' => SyncIssue.timeout,
    'ROOM_DATE_MISMATCH' => SyncIssue.wrongDay,
    'STALE_LIST' => SyncIssue.stale,
    'Failed' ||
    'The' ||
    'signal' ||
    'HTTP_500' ||
    'HTTP_502' ||
    'HTTP_503' ||
    'HTTP_504' => SyncIssue.network,
    _ => SyncIssue.incomplete,
  };
}
