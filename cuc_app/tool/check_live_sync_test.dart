// Optional, local-only verification of the exact native reader expressions.
// CUC_SYNC_SCRIPTS exports code only. CUC_SYNC_INPUT replays business results
// with mock WebView transport and an in-memory cache, never real credentials.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cuc_page/app/campus_app.dart';
import 'package:cuc_page/app/sync/campus_sync.dart';
import 'package:cuc_page/core/platform/campus_bridge.dart';
import 'package:cuc_page/core/platform/web_campus_bridge.dart';
import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'preview_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('cn.cuchelper/campus');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const dir = String.fromEnvironment('CUC_SYNC_SCRIPTS');
  if (dir.isNotEmpty) {
    test('export the five read-only jobs', () async {
      final jobs = <String, List<String>>{};
      final bridge = WebCampusBridge();
      for (final part in CampusPart.values) {
        final pair = jobs[part.name] = [];
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'eval');
          final args = call.arguments as Map;
          expect(args['origin'], part.site.origin);
          pair.add(args['script'] as String);
          return pair.length == 1 ? 'true' : '{"value":{}}';
        });
        await bridge.read(part);
        expect(pair.length, 2);
      }
      File(dir).writeAsStringSync(jsonEncode(jobs));
    });
    return;
  }
  final file = Platform.environment['CUC_SYNC_INPUT'];
  if (file == null) return;
  testWidgets(
    'sync and render actual records without printing their contents',
    (t) async {
      final records = jsonDecode(File(file).readAsStringSync()) as Json;
      if (Platform.isWindows) await t.runAsync(loadPreviewFonts);
      String? cache;
      int evaluations = 0, steps = 0, errors = 0;
      var origin = '';
      final saved = FlutterError.onError;
      FlutterError.onError = (_) => errors++;
      try {
        messenger.setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'navigate':
              origin = Uri.parse(call.arguments['url'] as String).origin;
              return null;
            case 'state':
              return {'origin': origin, 'ready': true};
            case 'eval':
              final part = CampusPart
                  .values[(evaluations ~/ 2) % CampusPart.values.length];
              if (part.site.origin != origin) throw StateError('Wrong origin');
              return evaluations++ % 2 == 0
                  ? 'true'
                  : jsonEncode({'value': records[part.name]});
            case 'writeCache':
              cache = call.arguments['value'];
              return null;
            case 'readCache':
              return cache;
            case 'restoreSession':
              return 'restored';
            case 'saveSession':
              return 'saved';
            case 'clear':
              cache = null;
              return null;
            case 'show':
              return null;
            default:
              throw StateError('Unknown platform call');
          }
        });
        Future<void> tap(Finder f) async {
          if (f.evaluate().isEmpty) throw StateError('Missing action $steps');
          await t.tap(f.first);
          await t.pumpAndSettle();
          steps++;
        }

        t.view.devicePixelRatio = 1;
        for (final width in [390.0, 1260.0]) {
          t.view.physicalSize = Size(width, 840);
          final s = CampusSync();
          final frame = GlobalKey();
          await t.pumpWidget(
            RepaintBoundary(
              key: frame,
              child: CampusApp(model: AppPreferences(), sync: s),
            ),
          );
          if (cache == null) {
            await t.pumpAndSettle();
            final path = Platform.environment['CUC_LOGIN_PREVIEW'];
            if (path != null) {
              final boundary =
                  frame.currentContext!.findRenderObject()
                      as RenderRepaintBoundary;
              await t.runAsync(() async {
                final image = await boundary.toImage();
                final png = await image.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                File(path).writeAsBytesSync(png!.buffer.asUint8List());
                image.dispose();
              });
            }
            // Supply a signed-in business page, never mimic the identity provider.
            unawaited(s.refresh());
          }
          await t.pumpAndSettle(const Duration(milliseconds: 330));
          if (s.updated.length != 5 || s.busy || cache == null) {
            throw StateError('Incomplete sync');
          }
          for (final tab in ['日程', '考试', '任务', '学业', '本学期课程', '今天']) {
            await tap(find.text(tab));
          }
          await tap(find.byTooltip('账号与同步'));
          await tap(find.byTooltip('关闭'));
          debugPrint(
            jsonEncode({
              'width': width,
              'synced': s.updated.length,
              'issues': s.issues.values.map((e) => e.name).toList(),
              'week': s.week?.week,
              'classes': s.week?.items.length,
              'tasks': s.tasks?.length,
              'courses': s.book?.courses.length,
              'groups': s.audit?.nodes.length,
              'exams': s.exams?.scheduled.length,
              'pending': s.exams?.pending?.length,
            }),
          );
          if (width > 400) {
            await s.signOut();
            await t.pumpAndSettle();
            if (s.hasData ||
                cache != null ||
                find.text('学校统一身份认证').evaluate().isEmpty) {
              throw StateError('Clear failed');
            }
          }
          await t.pumpWidget(const SizedBox());
          s.dispose();
        }
      } finally {
        FlutterError.onError = saved;
        debugPrint(
          jsonEncode({
            'steps': steps,
            'frameworkErrors': errors,
            'evals': evaluations,
            'cleared': cache == null,
          }),
        );
      }
      expect(errors, 0);
      expect(steps, 16);
      expect(evaluations, 20);
    },
  );
}
