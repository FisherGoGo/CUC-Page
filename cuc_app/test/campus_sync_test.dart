import 'dart:async';
import 'dart:convert';

import 'package:cuc_page/app/campus_app.dart';
import 'package:cuc_page/app/sync/campus_sync.dart';
import 'package:cuc_page/core/platform/campus_bridge.dart';
import 'package:cuc_page/core/platform/web_campus_bridge.dart';
import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';

class _Bridge implements CampusBridge {
  String? cache;
  final order = <String>[];
  SessionResult restored = SessionResult.restored;
  SessionResult saved = SessionResult.saved;
  Completer<SessionResult>? waitRestore, waitSave;
  SyncIssue? failedRestore;
  @override
  Future<SessionResult> restoreSession() async {
    order.add('restore');
    if (failedRestore case final issue?) throw issue;
    if (waitRestore != null) return waitRestore!.future;
    return restored;
  }

  @override
  Future<SessionResult> saveSession(CampusSite site) async {
    order.add('save-${site.name}');
    if (waitSave != null) return waitSave!.future;
    return saved;
  }

  Completer<void>? pausedWrite;
  bool badWrite = false, badClear = false, pendingClear = false;
  final connections = <(CampusSite, LoginMode)>[];
  final errors = <CampusSite, SyncIssue>{};
  final calls = <CampusPart>[];
  final data = <CampusPart, Json>{
    CampusPart.timetable: {
      'calendar': {'XQKSRQ': '2026-09-07', 'ZZC': 19},
      'week': 1,
      'periods': [
        for (final (i, p) in cucPeriods.indexed)
          {'DM': i + 1, 'KSSJ': time(p.start), 'JSSJ': time(p.end)},
      ],
      'classes': [],
    },
    CampusPart.audit: {'schema': 'cuc-audit/1', 'groups': [], 'roots': []},
    CampusPart.exams: {'exams': [], 'pendingExams': []},
    CampusPart.tasks: {
      'courseTasks': [
        {'title': '同步样本', 'id': 8},
      ],
    },
    CampusPart.courses: {'schema': 'cuc-courses/1', 'courses': []},
  };
  final failures = <CampusPart, int>{};
  final limited = <CampusPart>{};
  Completer<Json>? deferred;
  @override
  Future<void> connect(CampusSite site, LoginMode mode) async {
    order.add('navigate-${site.name}-${mode.name}');
    connections.add((site, mode));
    if (errors[site] case final e?) throw e;
  }

  @override
  Future<Json> read(CampusPart part) async {
    order.add('read-${part.name}');
    calls.add(part);
    if (limited.contains(part)) throw SyncIssue.rateLimited;
    if ((failures[part] ?? 0) > 0) {
      failures[part] = failures[part]! - 1;
      throw SyncIssue.login;
    }
    if (deferred != null) return deferred!.future;
    return data[part]!;
  }

  @override
  Future<Json> group(String plan, String id, int page) async {
    order.add('group-$id-$page');
    return {
      'group': '核心课',
      'total': 1,
      'pageNumber': page,
      'courses': [
        {'KCM': '程序设计', 'XF': 3},
      ],
    };
  }

  @override
  Future<String?> readCache() async {
    if (pendingClear) throw PlatformException(code: 'clear_failed');
    return cache;
  }

  @override
  Future<void> writeCache(String value) async {
    order.add('writeCache');
    if (badWrite) throw StateError('Simulated storage error');
    if (pausedWrite != null) await pausedWrite!.future;
    cache = value;
  }

  @override
  Future<void> clear() async {
    order.add('clear');
    if (badClear) throw StateError('Simulated clear error');
    cache = null;
  }

  @override
  void cancel() {}
  @override
  Future<void> hide() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Bridge api;
  late CampusSync sync;
  setUp(() {
    api = _Bridge();
    sync = CampusSync(bridge: api);
  });
  tearDown(() => sync.dispose());

  test(
    'a failed refresh never drops the most recent queued local mark',
    () async {
      await sync.refresh();
      final key = sync.work.single.key;
      api.pausedWrite = Completer<void>();
      final first = sync.mark(key);
      final second = sync.mark(key);
      api.errors[CampusSite.academic] = SyncIssue.network;
      api.errors[CampusSite.lms] = SyncIssue.network;
      await sync.refresh();
      api.pausedWrite!.complete();
      await Future.wait([first, second]);
      expect(sync.handled, isEmpty);
      expect(jsonDecode(api.cache!)['handled'], isEmpty);
    },
  );

  test(
    'logout from a progress listener cannot launch a stale connection',
    () async {
      bool requested = false;
      sync.addListener(() {
        if (sync.busy && !requested) {
          requested = true;
          unawaited(sync.signOut());
        }
      });
      await sync.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(api.order, ['clear']);
      expect(sync.hasData, isFalse);
    },
  );

  test(
    'group lookup uses the injected bridge and rejects a superseded plan',
    () async {
      api.data[CampusPart.audit] = {
        'schema': 'cuc-audit/1',
        'plan': '主修',
        'groups': [
          {'KZH': '07', 'KZM': '核心课', 'childIndexes': []},
        ],
        'roots': [0],
      };
      await sync.refresh();
      final original = sync.audit!;
      final node = original.nodes.single;
      final page = await sync.group(original, node, 1);
      expect(page.courses.single.title, '程序设计');
      expect(page.hasNextPage(1), isFalse);
      expect(api.order.last, 'group-07-1');
      expect(sync.busy, isFalse);
      await sync.refresh();
      await expectLater(
        sync.group(original, node, 1),
        throwsA(SyncIssue.unavailable),
      );
      await expectLater(
        sync.group(sync.audit!, node, 1),
        throwsA(SyncIssue.unavailable),
      );
      expect(api.order.where((e) => e.startsWith('group-')), hasLength(1));
    },
  );

  test(
    'local handling survives refresh and offline restore until logout',
    () async {
      await sync.refresh();
      final key = sync.work.single.key;
      await Future.wait([sync.mark(key), sync.mark(key), sync.mark(key)]);
      await sync.refresh();
      api.errors[CampusSite.academic] = SyncIssue.network;
      api.errors[CampusSite.lms] = SyncIssue.network;
      final copy = CampusSync(bridge: api);
      addTearDown(copy.dispose);
      await copy.restore();
      await Future<void>.delayed(Duration.zero);
      expect(copy.handled, {key});
      expect(copy.work.single.title, '同步样本');
      await copy.mark(key);
      expect(copy.handled, isEmpty);
      await copy.mark(key);
      await copy.signOut();
      expect(copy.handled, isEmpty);
      expect(api.cache, isNull);
    },
  );

  test(
    'mixed course lengths expand once and survive offline restart',
    () async {
      const row = {'SKXQ': 1, 'KSJC': 3, 'JSJC': 4, 'KCM': '实验课'};
      api.data[CampusPart.timetable] = {
        ...api.data[CampusPart.timetable]!,
        'calendar': {'XQKSRQ': '2026-09-07', 'ZZC': 19, 'ZJXZC': 17},
        'week': 16,
        'classes': [
          {...row, 'KCM': '教务本周调整'},
        ],
        'termClasses': [
          {...row, 'SKZC': '01010101', 'ZCMC': '2-8周(双)'},
          {...row, 'KCM': '后半学期', 'SKZC': '00000000011111111'},
          {...row, 'KCM': '单周课', 'SKXQ': 3, 'SKZC': '0000000000101010100'},
        ],
      };
      await sync.refresh();
      expect(sync.issues, isEmpty);
      expect(api.calls.where((p) => p == CampusPart.timetable), hasLength(1));
      void verify(CampusSync s) {
        expect(s.calendar.map((w) => w.week), List.generate(19, (i) => i + 1));
        List<int> scheduled(String name) => [
          for (final w in s.calendar)
            if (w.items.any((l) => l.name == name)) w.week,
        ];
        expect(scheduled('实验课'), [2, 4, 6, 8]);
        expect(scheduled('单周课'), [11, 13, 15, 17]);
        expect(scheduled('后半学期'), [10, 11, 12, 13, 14, 15, 17]);
        expect(s.weekAt(s.week!.first)!.items.single.name, '教务本周调整');
        expect(s.calendar.skip(17).expand((w) => w.items), isEmpty);
      }

      verify(sync);
      api.errors[CampusSite.academic] = SyncIssue.network;
      api.errors[CampusSite.lms] = SyncIssue.network;
      final copy = CampusSync(bridge: api);
      addTearDown(copy.dispose);
      await copy.restore();
      await Future<void>.delayed(Duration.zero);
      verify(copy);
    },
  );

  test('distinguish a missing semester from invalid scheduling data', () async {
    final data = api.data[CampusPart.timetable]!;
    data['warnings'] = ['TERM_PARTIAL'];
    await sync.refresh();
    expect(sync.statusText, contains('课表未能下载'));
    data.remove('warnings');
    data['termClasses'] = [
      {'SKZC': ''},
    ];
    await sync.refresh();
    expect(sync.statusText, contains('排课格式异常'));
    expect(sync.calendar, hasLength(1));
  });

  test(
    'partial term download keeps earlier weeks while updating this week',
    () async {
      final base = api.data[CampusPart.timetable]!;
      const row = {'KCM': '专业课', 'SKXQ': 2, 'KSJC': 1, 'JSJC': 2};
      api.data[CampusPart.timetable] = {
        ...base,
        'termClasses': [
          {...row, 'SKZC': '0100000000000000000'},
        ],
      };
      await sync.refresh();
      expect(sync.calendar.length, 19);
      api.data[CampusPart.timetable] = {
        ...base,
        'termClasses': [null],
        'classes': [row],
      };
      await sync.refresh();
      expect(sync.calendar.length, 19);
      expect(sync.week!.items.single.name, '专业课');
      expect(sync.weekAt(sync.week!.first + 7)!.items.single.name, '专业课');
      expect(sync.issues[CampusPart.timetable], SyncIssue.partial);
      expect(sync.statusText, contains('沿用上次的课表'));
      expect(sync.alerts, isEmpty);
    },
  );

  test(
    'fresh install never contacts the school without an explicit action',
    () async {
      await sync.restore();
      expect(api.connections, isEmpty);
      expect(api.order, isEmpty);
      await sync.signIn(wechat: true);
      expect(api.order.first, 'clear');
      expect(api.connections, [
        (CampusSite.academic, LoginMode.wechat),
        (CampusSite.lms, LoginMode.silent),
      ]);
      expect(sync.updated, hasLength(5));
      expect(sync.issues, isEmpty);
      expect(sync.book!.courses, isEmpty);
      expect(jsonDecode(api.cache!)['schema'], 'campus/1');
      expect(
        api.order,
        containsAllInOrder([
          'read-timetable',
          'writeCache',
          'save-academic',
          'read-exams',
          'read-audit',
          'writeCache',
          'save-academic',
          'navigate-lms-silent',
          'read-tasks',
          'writeCache',
          'save-lms',
          'read-courses',
          'writeCache',
          'save-lms',
        ]),
      );
    },
  );
  test(
    'restore offline keeps previous content and stamps even when auth expires',
    () async {
      await sync.refresh();
      final dates = Map.of(sync.updated);
      api.errors[CampusSite.academic] = SyncIssue.login;
      api.errors[CampusSite.lms] = SyncIssue.network;
      final copy = CampusSync(
        bridge: api,
        clock: () => DateTime.now().add(const Duration(days: 1)),
      );
      addTearDown(copy.dispose);
      await copy.restore();
      await Future<void>.delayed(Duration.zero);
      expect(copy.busy, isFalse);
      expect(copy.updated, dates);
      expect(copy.needsLogin, isTrue);
      expect(copy.tasks?.single.title, '同步样本');
      expect(copy.issues[CampusPart.courses], SyncIssue.network);
      expect(
        api.order
            .skipWhile((s) => s != 'restore')
            .where((s) => s.startsWith('save-')),
        isEmpty,
      );
      expect(copy.sessionNote, isNull);
    },
  );
  test(
    'authentication refresh retries once and affects only that site',
    () async {
      api.failures[CampusPart.tasks] = 2;
      await sync.refresh();
      expect(api.connections.map((e) => e.$1), [
        CampusSite.academic,
        CampusSite.lms,
        CampusSite.lms,
      ]);
      expect(sync.week, isNotNull);
      expect(sync.tasks, isNull);
      expect(sync.issues[CampusPart.courses], SyncIssue.login);
      final original = sync.week;
      await sync.refresh(only: CampusSite.lms);
      expect(sync.week, same(original));
      expect(sync.issues, isEmpty);
      expect(api.connections, hasLength(4));
    },
  );
  test('bad section cannot overwrite the last good record', () async {
    await sync.refresh();
    final saved = sync.tasks;
    api.data[CampusPart.tasks] = {
      'courseTasks': [{}],
    };
    api.data[CampusPart.exams] = {'exams': [], 'pendingExams': null};
    await sync.refresh();
    expect(sync.tasks, same(saved));
    expect(sync.issues[CampusPart.tasks], SyncIssue.incomplete);
    expect(sync.issues[CampusPart.exams], SyncIssue.partial);
    expect(
      jsonDecode(api.cache!)['tasks']['value']['courseTasks'][0]['title'],
      '同步样本',
    );
  });
  test(
    'logout beats a delayed response and overlapping refreshes are suppressed',
    () async {
      api.deferred = Completer<Json>();
      final first = sync.refresh();
      await Future<void>.delayed(Duration.zero);
      await sync.refresh();
      await sync.signOut();
      api.deferred!.complete(api.data[CampusPart.timetable]!);
      await first;
      expect(api.calls, [CampusPart.timetable]);
      expect(sync.hasData, isFalse);
      expect(api.cache, isNull);
      expect(sync.busy, isFalse);
    },
  );
  test(
    'cache error is visible and interrupted clear blocks any new connection',
    () async {
      api.badWrite = true;
      await sync.refresh();
      expect(sync.week, isNotNull);
      expect(sync.notice, SyncIssue.storage.label);
      expect(api.order.where((e) => e.startsWith('save-')), isEmpty);
      api.badClear = true;
      await sync.signOut();
      api.connections.clear();
      await sync.signIn(wechat: false);
      expect(api.connections, isEmpty);
      api.badClear = false;
      await sync.signOut();
      expect(sync.clearFailed, isFalse);
      api.pendingClear = true;
      await sync.restore();
      expect(sync.clearFailed, isTrue);
    },
  );

  test(
    'offline fallback keeps the old stamp and logout clears both copies',
    () async {
      await sync.refresh();
      final stamp = sync.updated[CampusPart.tasks];
      api.data[CampusPart.tasks] = {
        'courseTasks': [
          {'id': 8, 'title': '新版'},
        ],
      };
      await sync.refresh(only: CampusSite.lms);
      final Json decoded = jsonDecode(api.cache!);
      decoded['tasks']['value']['courseTasks'] = [{}];
      api.cache = jsonEncode(decoded);
      api.errors[CampusSite.lms] = SyncIssue.network;
      api.connections.clear();
      final restored = CampusSync(bridge: api);
      addTearDown(restored.dispose);
      await restored.restore();
      await Future<void>.delayed(Duration.zero);
      expect(restored.recovered, {CampusPart.tasks});
      expect(restored.updated[CampusPart.tasks], stamp);
      expect(restored.work.single.title, '同步样本');
      expect(restored.issues[CampusPart.tasks], SyncIssue.network);
      expect(api.connections.single.$1, CampusSite.lms);
      await restored.signOut();
      expect(api.cache, isNull);
      expect(restored.cached, isEmpty);
      expect(restored.recovered, isEmpty);
      expect(restored.work, isEmpty);
    },
  );
  test('failure of a single still-fresh section survives restart as a targeted retry', () async {
    await sync.refresh();
    api.calls.clear();
    api.errors[CampusSite.lms] = SyncIssue.network;
    await sync.refreshPart(CampusPart.tasks);
    await Future<void>.delayed(Duration.zero);
    expect(jsonDecode(api.cache!)['retry'], ['tasks']);
    api.errors.clear();
    final restored = CampusSync(bridge: api);
    addTearDown(restored.dispose);
    await restored.restore();
    await Future<void>.delayed(Duration.zero);
    expect(api.calls, [CampusPart.tasks]);
    expect(restored.cached, isNot(contains(CampusPart.tasks)));
    expect(restored.cached, contains(CampusPart.courses));
    expect(restored.issues, isEmpty);
  });
  test('a successful local retry clears a storage notice', () async {
    await sync.refresh();
    api.badWrite = true;
    await sync.mark('1');
    expect(sync.notice, SyncIssue.storage.label);
    api.badWrite = false;
    await sync.mark('2');
    expect(sync.notice, isNull);
    expect(jsonDecode(api.cache!)['handled'], ['1', '2']);
  });
  test('fresh restart is local, foreground fetches only expired parts, manual forces all', () async {
    var time = DateTime.utc(2026, 12, 22, 3);
    final first = CampusSync(bridge: api, clock: () => time);
    addTearDown(first.dispose);
    await first.refresh();
    time = time.add(const Duration(minutes: 1));
    api.calls.clear();
    api.order.clear();
    api.connections.clear();
    final second = CampusSync(bridge: api, clock: () => time);
    addTearDown(second.dispose);
    await second.restore();
    await Future<void>.delayed(Duration.zero);
    expect(second.hasData, isTrue);
    expect(second.cached, CampusPart.values.toSet());
    expect(second.statusText, contains('本机缓存'));
    expect(second.work.single.title, '同步样本');
    expect(api.order, ['restore']);
    expect(api.connections, isEmpty);
    time = time.add(const Duration(minutes: 4));
    await second.refreshDue();
    expect(api.calls, [CampusPart.tasks]);
    expect(api.connections.single.$1, CampusSite.lms);
    api.calls.clear();
    time = time.add(const Duration(minutes: 5));
    await second.refreshDue();
    expect(api.calls, [CampusPart.timetable, CampusPart.tasks]);
    api.calls.clear();
    await second.refresh();
    expect(api.calls, CampusPart.values);
    expect(api.order.where((action) => action == 'restore'), hasLength(1));
  });
  test('foreground refresh retries stale errors with a cooldown and no cross-site reads', () async {
    var time = DateTime.utc(2026, 12, 22, 4);
    final subject = CampusSync(bridge: api, clock: () => time);
    addTearDown(subject.dispose);
    await subject.refresh();
    api.errors[CampusSite.lms] = SyncIssue.network;
    await subject.refresh(only: CampusSite.lms);
    api.errors.clear();
    api.calls.clear();
    await subject.refreshDue();
    expect(api.calls, isEmpty);
    time = time.add(const Duration(minutes: 1));
    await subject.refreshDue();
    expect(api.calls, [CampusPart.tasks, CampusPart.courses]);
    expect(subject.issues, isEmpty);
  });
  test('automatic refresh crosses Beijing midnight and recovers from future stamps', () async {
    var time = DateTime.utc(2026, 12, 22, 15, 59);
    final subject = CampusSync(bridge: api, clock: () => time);
    addTearDown(subject.dispose);
    await subject.refresh();
    api.calls.clear();
    time = time.add(const Duration(minutes: 1));
    await subject.refreshDue();
    expect(api.calls, CampusPart.values);
    api.calls.clear();
    time = time.subtract(const Duration(minutes: 1));
    await subject.refreshDue();
    expect(api.calls, CampusPart.values);
  });
  test('cold start restores once, validates online and rotates each site separately', () async {
    await sync.signIn(wechat: false);
    api.order.clear();
    api.data[CampusPart.tasks] = {
      'courseTasks': [
        {'title': '本次在线响应'},
      ],
    };
    final other = CampusSync(
      bridge: api,
      clock: () => DateTime.now().add(const Duration(days: 1)),
    );
    addTearDown(other.dispose);
    await other.restore();
    await Future<void>.delayed(Duration.zero);
    expect(other.tasks!.single.title, '本次在线响应');
    expect(api.order.first, 'restore');
    expect(
      api.order,
      containsAllInOrder([
        'restore',
        'navigate-academic-silent',
        'read-timetable',
        'save-academic',
        'navigate-lms-silent',
        'read-tasks',
        'save-lms',
      ]),
    );
    await other.refresh(only: CampusSite.lms);
    expect(api.order.where((s) => s == 'restore'), hasLength(1));
    expect(api.order.where((s) => s == 'save-academic'), hasLength(1));
    expect(api.order.where((s) => s == 'save-lms'), hasLength(2));
    expect(other.sessionNote, contains('加密保存'));
  });
  test('read cached data during restore, logout invalidates pending native callback', () async {
    await sync.refresh();
    api.order.clear();
    api.waitRestore = Completer<SessionResult>();
    final other = CampusSync(bridge: api);
    addTearDown(other.dispose);
    await other.restore();
    expect(other.hasData, isTrue);
    expect(other.busy, isTrue);
    expect(api.order, ['restore']);
    await other.refresh();
    await other.signOut();
    expect(api.order, ['restore', 'clear']);
    api.waitRestore!.complete(SessionResult.restored);
    await Future<void>.delayed(Duration.zero);
    expect(api.order, ['restore', 'clear']);
    expect(other.hasData, isFalse);
    expect(other.sessionNote, isNull);
    expect(api.cache, isNull);
  });
  test(
    'logout immediately clears despite an unfinished native checkpoint',
    () async {
      api.waitSave = Completer<SessionResult>();
      final request = sync.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(api.order.last, 'save-academic');
      await sync.signOut();
      expect(api.order.last, 'clear');
      api.waitSave!.complete(SessionResult.saved);
      await request;
      expect(api.order.last, 'clear');
      expect(sync.hasData, isFalse);
      expect(sync.sessionNote, isNull);
      expect(api.cache, isNull);
    },
  );
  test('missing native support does not break valid WebView login', () async {
    await sync.refresh();
    api.restored = SessionResult.unavailable;
    api.saved = SessionResult.unavailable;
    final other = CampusSync(bridge: api);
    addTearDown(other.dispose);
    await other.restore();
    await Future<void>.delayed(Duration.zero);
    expect(other.updated, hasLength(5));
    expect(other.needsLogin, isFalse);
    expect(other.sessionNote, contains('未能'));
  });
  test('expired SSO never opens a login window on its own', () async {
    await sync.refresh();
    api.order.clear();
    api.errors[CampusSite.academic] = SyncIssue.login;
    final other = CampusSync(
      bridge: api,
      clock: () => DateTime.now().add(const Duration(days: 1)),
    );
    addTearDown(other.dispose);
    await other.restore();
    await Future<void>.delayed(Duration.zero);
    expect(api.order.take(4), [
      'restore',
      'navigate-academic-silent',
      'navigate-academic-reconnect',
      'navigate-lms-silent',
    ]);
    expect(other.needsLogin, isTrue);
    expect(api.order, isNot(contains('save-academic')));
    expect(api.order, contains('save-lms'));
  });
  test('a cancelled first login clears incomplete web state', () async {
    api.errors[CampusSite.academic] = SyncIssue.cancelled;
    await sync.signIn(wechat: true);
    expect(api.order, ['clear', 'navigate-academic-wechat', 'clear']);
    expect(sync.hasData, isFalse);
    expect(sync.notice, SyncIssue.cancelled.label);
    expect(sync.busy, isFalse);
  });
  test('timeout during restore leaves offline records without starting a competing request', () async {
    await sync.refresh();
    api.order.clear();
    api.failedRestore = SyncIssue.timeout;
    final other = CampusSync(bridge: api);
    addTearDown(other.dispose);
    await other.restore();
    await Future<void>.delayed(Duration.zero);
    expect(api.order, ['restore']);
    expect(other.hasData, isTrue);
    expect(other.statusText, SyncIssue.timeout.label);
  });
  test(
    'method channel returns only whitelisted session status strings',
    () async {
      const ch = MethodChannel('cn.cuchelper/test');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final bridge = WebCampusBridge(channel: ch);
      messenger.setMockMethodCallHandler(ch, (call) async {
        if (call.method == 'restoreSession') {
          expect(call.arguments, isNull);
          return 'restored';
        }
        expect(call.method, 'saveSession');
        expect(call.arguments, {'site': 'lms'});
        return 'unexpected';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(ch, null));
      expect(await bridge.restoreSession(), SessionResult.restored);
      expect(
        await bridge.saveSession(CampusSite.lms),
        SessionResult.unavailable,
      );
    },
  );
  test('silent visits reuse each site before a hidden login retry', () async {
    const ch = MethodChannel('cn.cuchelper/test');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final bridge = WebCampusBridge(channel: ch);
    final urls = <String>[];
    late CampusSite target;
    messenger.setMockMethodCallHandler(ch, (call) async {
      if (call.method == 'navigate') {
        expect(call.arguments['visible'], false);
        urls.add(call.arguments['url'] as String);
        return null;
      }
      expect(call.method, 'state');
      return {'ready': true, 'origin': target.origin};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(ch, null));
    for (final site in [CampusSite.academic, CampusSite.lms]) {
      target = site;
      await bridge.connect(site, LoginMode.silent);
      await bridge.connect(site, LoginMode.reconnect);
    }
    expect(urls.length, 4);
    expect(urls.first, CampusSite.academic.url);
    final login = Uri.parse(urls[1]);
    expect(login.origin, 'https://sso.cuc.edu.cn');
    expect(login.path, '/authserver/login');
    expect(login.queryParameters, {'service': CampusSite.academic.url});
    expect(urls[2], 'https://courses.cuc.edu.cn/user/index');
    expect(urls.last, 'https://courses.cuc.edu.cn/login?next=/user/index');
  });
  test(
    'native bridge uses the official QR page and stops if user closes it',
    () async {
      const ch = MethodChannel('cn.cuchelper/test');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final urls = <String>[];
      messenger.setMockMethodCallHandler(ch, (call) async {
        if (call.method == 'navigate') {
          urls.add(call.arguments['url'] as String);
          expect(call.arguments['visible'], urls.length == 2);
          return null;
        }
        expect(call.method, 'state');
        return urls.length == 1
            ? {'ready': true, 'origin': 'https://sso.cuc.edu.cn'}
            : {'cancelled': true};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(ch, null));
      await expectLater(
        WebCampusBridge(channel: ch)
            .connect(CampusSite.academic, LoginMode.wechat),
        throwsA(SyncIssue.cancelled),
      );
      expect(Uri.parse(urls.last).queryParameters['type'], 'weixin');
      expect(
        Uri.parse(urls.last).queryParameters['success'],
        CampusSite.academic.url,
      );
    },
  );
  for (final part in [CampusPart.exams, CampusPart.audit]) {
    test('wait for delayed module initialization for ${part.name}', () async {
      const ch = MethodChannel('cn.cuchelper/test');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var attempts = 0, checks = 0, opened = 0;
      final slug = part == CampusPart.exams ? 'studentWdksapApp' : 'xywccx';
      messenger.setMockMethodCallHandler(ch, (call) async {
        final args = call.arguments;
        if (call.method == 'navigate') {
          expect(args['url'], contains('/$slug/*default/index.do'));
          expect(args['visible'], false);
          opened++;
          return null;
        }
        if (call.method == 'state') {
          return {'ready': true, 'origin': part.site.origin};
        }
        expect(call.method, 'eval');
        final script = args['script'] as String;
        if (script.contains("performance.getEntriesByType")) {
          expect(script, contains('/$slug/modules/'));
          return ++checks == 1 ? 'false' : 'true';
        }
        if (script.contains('Object.defineProperty')) {
          if (attempts == 1) expect(checks, 2);
          attempts++;
          return 'true';
        }
        return attempts == 1
            ? '{"error":"ACCESS_DENIED"}'
            : '{"value":{"ok":true}}';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(ch, null));
      expect(await WebCampusBridge(channel: ch).read(part), {'ok': true});
      expect(attempts, 2);
      expect(opened, 1);
    });
  }
  test('rate limit stops the affected site only, and foreground waits five minutes', () async {
    var now = DateTime.utc(2026, 12, 21, 12);
    final client = CampusSync(bridge: api, clock: () => now);
    addTearDown(client.dispose);
    await client.refresh();
    final dates = Map.of(client.updated);
    api.limited.add(CampusPart.exams);
    api.calls.clear();
    api.connections.clear();
    await client.refresh();
    expect(api.calls, [
      CampusPart.timetable,
      CampusPart.exams,
      CampusPart.tasks,
      CampusPart.courses,
    ]);
    expect(api.connections, hasLength(2));
    expect(client.issues, {
      CampusPart.exams: SyncIssue.rateLimited,
      CampusPart.audit: SyncIssue.rateLimited,
    });
    expect(client.updated[CampusPart.audit], dates[CampusPart.audit]);
    api.limited.clear();
    api.calls.clear();
    now = now.add(const Duration(minutes: 4));
    await client.refreshDue();
    expect(api.calls, isEmpty);
    now = now.add(const Duration(minutes: 1));
    await client.refreshDue();
    expect(api.calls, [CampusPart.exams, CampusPart.audit, CampusPart.tasks]);
    expect(client.issues, isEmpty);
  });

  test(
    'local polling never restarts a reader and maps 429 independently of login',
    () async {
      const ch = MethodChannel('cn.cuchelper/test');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var starts = 0, polls = 0;
      messenger.setMockMethodCallHandler(ch, (call) async {
        expect(call.method, 'eval');
        final script = call.arguments['script'] as String;
        if (script.contains('Object.defineProperty')) {
          expect(script, contains('setTimeout'));
          starts++;
          return 'true';
        }
        expect(script, contains('clearTimeout'));
        return ++polls == 1 ? 'false' : '{"error":"HTTP_429"}';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(ch, null));
      await expectLater(
        WebCampusBridge(channel: ch).read(CampusPart.exams),
        throwsA(SyncIssue.rateLimited),
      );
      expect(starts, 1);
      expect(polls, 2);
    },
  );

  test(
    'large web results decode through a worker and malformed JSON stays local',
    () async {
      const ch = MethodChannel('cn.cuchelper/test');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final expected = {'sample': '课' * (130 * 1024)};
      var raw = jsonEncode({'value': expected});
      messenger.setMockMethodCallHandler(ch, (call) async {
        final script = call.arguments['script'] as String;
        return script.contains('Object.defineProperty') ? 'true' : raw;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(ch, null));
      final bridge = WebCampusBridge(channel: ch);
      expect(await bridge.read(CampusPart.tasks), expected);
      raw = '{bad';
      await expectLater(
        bridge.read(CampusPart.tasks),
        throwsA(SyncIssue.incomplete),
      );
    },
  );

  test('a second 403 can only re-confirm the current student once', () async {
    const ch = MethodChannel('cn.cuchelper/test');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    int confirmations = 0, reads = 0;
    bool confirming = false;
    messenger.setMockMethodCallHandler(ch, (call) async {
      if (call.method == 'navigate') return null;
      if (call.method == 'state') {
        return {'ready': true, 'origin': CampusSite.academic.origin};
      }
      final script = call.arguments['script'] as String;
      if (script.contains('Object.defineProperty')) {
        confirming = script.contains('confirmStudent(');
        if (confirming) {
          confirmations++;
          expect(script, contains('("studentWdksapApp")'));
        } else {
          reads++;
        }
        return 'true';
      }
      if (script.contains('performance.getEntriesByType')) return 'true';
      return confirming
          ? '{"value":{"confirmed":true}}'
          : '{"error":"ACCESS_DENIED"}';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(ch, null));
    await expectLater(
      WebCampusBridge(channel: ch).read(CampusPart.exams),
      throwsA(SyncIssue.permission),
    );
    expect(confirmations, 1);
    expect(reads, 3);
  });
  testWidgets(
    'a failed site can be retried alone without signing out or losing local state',
    (t) async {
      await sync.refresh();
      final task = sync.work.single;
      await sync.mark(task.key);
      api.errors[CampusSite.lms] = SyncIssue.login;
      await sync.refresh(only: CampusSite.lms);
      expect(sync.needsLogin, isTrue);
      final prefs = AppPreferences()..saveError = true;
      await t.pumpWidget(CampusApp(model: prefs, sync: sync));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('账号与同步'));
      await t.pumpAndSettle();
      expect(find.text('重新认证'), findsOneWidget);
      expect(find.textContaining('显示偏好暂时无法保存'), findsOneWidget);
      api.calls.clear();
      api.errors.clear();
      await t.ensureVisible(find.text('重试畅课'));
      await t.pumpAndSettle();
      await t.tap(find.text('重试畅课'));
      await t.pumpAndSettle();
      expect(api.calls, [CampusPart.tasks, CampusPart.courses]);
      expect(find.text('同步畅课'), findsOneWidget);
      expect(find.text('重新认证'), findsNothing);
      expect(sync.handled, contains(task.key));
      await t.ensureVisible(find.text('退出本机登录'));
      await t.pumpAndSettle();
      await t.tap(find.text('退出本机登录'));
      await t.pumpAndSettle();
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      expect(sync.hasData, isTrue);
      expect(api.cache, isNotNull);
      await t.pumpWidget(const SizedBox());
    },
  );
  for (final size in [const Size(320, 640), const Size(1300, 830)]) {
    testWidgets('gate, account panel and sign-out at $size', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(CampusApp(model: AppPreferences(), sync: sync));
      await t.pumpAndSettle();
      expect(find.text('浏览离线演示'), findsOneWidget);
      await t.ensureVisible(find.text('学校统一身份认证'));
      await t.tap(find.text('学校统一身份认证'));
      await t.pumpAndSettle();
      expect(sync.hasData, isTrue);
      await t.tap(find.byTooltip('账号与同步'));
      await t.pumpAndSettle();
      expect(find.text('同步畅课'), findsOneWidget);
      api.calls.clear();
      final taskOnly = find.byTooltip('单独同步畅课待办');
      await t.ensureVisible(taskOnly);
      await t.pumpAndSettle();
      await t.tap(taskOnly);
      await t.pumpAndSettle();
      expect(api.calls, [CampusPart.tasks]);
      await t.ensureVisible(find.text('退出本机登录'));
      await t.pumpAndSettle();
      await t.tap(find.text('退出本机登录'));
      await t.pumpAndSettle();
      await t.tap(find.text('退出并清除'));
      await t.pumpAndSettle();
      expect(find.text('学校统一身份认证'), findsOneWidget);
      expect(api.cache, isNull);
      expect(t.takeException(), isNull);
    });
  }
}
