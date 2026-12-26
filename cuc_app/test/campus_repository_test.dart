import 'dart:async';
import 'dart:convert';

import 'package:cuc_page/app/preview_data.dart';
import 'package:cuc_page/app/sync/campus_repository.dart';
import 'package:cuc_page/core/platform/campus_bridge.dart';
import 'package:cuc_page/core/storage/campus_cache.dart';
import 'package:flutter_test/flutter_test.dart';

class _Disk implements CachePort {
  final writes = <String>[];
  final first = Completer<void>();
  @override
  Future<String?> readCache() async => writes.lastOrNull;
  @override
  Future<void> writeCache(String value) async {
    writes.add(value);
    if (writes.length == 1) await first.future;
  }
}

void main() {
  final today = DateTime.utc(2026, 12, 30, 10, 11);
  const items = {
    'courseTasks': [
      {'id': 7, 'title': '实验'},
    ],
  };

  test(
    'read a v0.6.1 frame with a corrupt date and another corrupt payload',
    () {
      final wire = jsonEncode({
        'schema': 'campus/1',
        'handled': ['homework//7', null],
        'alerts': {'key': '旧提醒', 'invalid': false},
        'tasks': {'at': '2026-12-30T10:11:00.000Z', 'value': items},
        'exams': {'at': 'invalid', 'value': {}},
        'audit': {'at': '2026-12-30T10:11:00.000Z', 'value': {}},
        'futurePart': {'value': 'not a known schema'},
      });
      final repo = CampusRepository()..restore(CacheFrame.decode(wire), today);
      expect(repo.handled, {'homework//7'});
      expect(repo.alerts, {'key': '旧提醒'});
      expect(repo.updated, {CampusPart.tasks: today});
      expect(repo.issues, {
        CampusPart.audit: SyncIssue.incomplete,
        CampusPart.exams: SyncIssue.incomplete,
      });
      expect(repo.work.single.title, '实验');
      expect(() => repo.handled.clear(), throwsUnsupportedError);
      expect(() => repo.alerts.clear(), throwsUnsupportedError);
      final copy = CampusRepository()
        ..restore(CacheFrame.decode(repo.snapshot().encode()), today);
      expect(copy.work.single.title, '实验');
      expect(copy.issues, isEmpty);
      expect(
        () => CacheFrame.decode('{"schema":"campus/2"}'),
        throwsFormatException,
      );
    },
  );

  test(
    'projection failure is atomic and work only rebuilds for its dependencies',
    () {
      final repo = CampusRepository()
        ..accept(CampusPart.tasks, items, today, today);
      final work = repo.work;
      final wire = repo.snapshot().encode();
      expect(
        () => repo.accept(
          CampusPart.tasks,
          {
            'courseTasks': [{}],
          },
          today,
          today,
        ),
        throwsFormatException,
      );
      expect(repo.snapshot().encode(), wire);
      repo.toggle(work.single.key);
      repo.accept(
        CampusPart.exams,
        {'exams': [], 'pendingExams': []},
        today,
        today,
      );
      expect(repo.work, same(work));
      repo.accept(
        CampusPart.courses,
        {'schema': 'cuc-courses/1', 'courses': []},
        today,
        today,
      );
      expect(repo.work, isNot(same(work)));
      repo.clear();
      expect(repo.snapshot().records, isEmpty);
      expect(repo.work, isEmpty);
      expect(repo.handled, isEmpty);
      expect(repo.hasData, isFalse);
    },
  );

  test('rapid local edits coalesce to one latest queued disk write', () async {
    final disk = _Disk();
    final cache = CampusCache(disk);
    final repo = CampusRepository()
      ..accept(CampusPart.tasks, items, today, today);
    final pending = [cache.write(repo.snapshot)];
    var snapshots = 0;
    for (var i = 0; i < 50; i++) {
      repo.toggle('第$i项');
      pending.add(
        cache.write(() {
          snapshots++;
          return repo.snapshot();
        }),
      );
    }
    expect(disk.writes, hasLength(1));
    disk.first.complete();
    expect(await Future.wait(pending), everyElement(isTrue));
    expect(disk.writes, hasLength(2));
    expect(snapshots, 1);
    expect((await cache.read())!.handled, repo.handled);
  });

  test('large frames decode away from the UI isolate', () async {
    final disk = _Disk()..first.complete();
    final cache = CampusCache(disk);
    final repo = CampusRepository()
      ..accept(
        CampusPart.tasks,
        {
          'courseTasks': [
            {'id': 7, 'title': '中文"\\\n🙂' * 30000},
          ],
        },
        today,
        today,
      );
    await cache.write(repo.snapshot);
    final restored = CampusRepository()..restore((await cache.read())!, today);
    expect(restored.work.single.title, repo.work.single.title);
  });

  test(
    'pending local writes serialize and stale writes cannot cross profiles',
    () async {
      final disk = _Disk();
      final cache = CampusCache(disk);
      final repo = CampusRepository()
        ..accept(CampusPart.tasks, items, today, today);
      final first = cache.write(repo.snapshot);
      repo.toggle('old');
      final queued = cache.write(repo.snapshot);
      expect(disk.writes, hasLength(1));
      cache.invalidate();
      repo.clear();
      repo.toggle('new');
      final next = cache.write(repo.snapshot);
      disk.first.complete();
      expect(await first, isFalse);
      expect(await queued, isFalse);
      expect(await next, isTrue);
      expect(disk.writes, hasLength(2));
      expect((await cache.read())!.handled, {'new'});
    },
  );

  test(
    'preview ignores account actions and remains an isolated session',
    () async {
      final demo = previewSession();
      addTearDown(demo.dispose);
      final content = demo.work;
      await demo.restore();
      await demo.refresh();
      await demo.signIn(wechat: true);
      await demo.signOut();
      expect(demo.work, same(content));
      expect(demo.lastAttempt, isNull);
      expect(demo.sessionNote, isNull);
      expect(demo.needsAttention, isFalse);
    },
  );
}
