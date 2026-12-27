// Run the debug executable four times in order with CUC_SESSION_SMOKE=1
// and CUC_SESSION_PHASE=seed, restore, clean, then recover. The dedicated synthetic
// profile rejects network navigation in native code.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const _campus = MethodChannel('cn.cuchelper/campus');

Future<void> main() async {
  if (!kDebugMode || Platform.environment['CUC_SESSION_SMOKE'] != '1') exit(2);
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  final phase = Platform.environment['CUC_SESSION_PHASE'];
  try {
    await _run(phase).timeout(const Duration(minutes: 1));
    stdout.writeln('session smoke $phase OK');
    exit(0);
  } catch (error) {
    stderr.writeln('session smoke $phase failed ${error.runtimeType}');
    exit(1);
  }
}

Future<void> _expect(String method, Object want, [String? site]) async {
  final answer = await _campus.invokeMethod<Object>(
    method,
    site == null ? null : {'site': site},
  );
  if (answer != want) {
    stderr.writeln('session smoke unexpected $method');
    throw StateError('Unexpected status');
  }
  stdout.writeln('session smoke $method OK');
}

Future<void> _run(String? phase) async {
  switch (phase) {
    case 'seed':
      await _campus.invokeMethod<void>('clear');
      try {
        await _campus.invokeMethod<void>('openActivity', {
          'courseId': '0',
          'activityId': '0',
        });
        throw StateError('Fixture must not launch external activities');
      } on PlatformException catch (error) {
        if (error.code != 'blocked') rethrow;
      }
      try {
        await _campus.invokeMethod<void>('openService', {'service': 'unknown'});
        throw StateError('Fixture must not launch school services');
      } on PlatformException catch (error) {
        if (error.code != 'blocked') rethrow;
      }
      await _expect('seedFixture', true);
      await _expect('saveSession', 'unavailable', 'other');
      await _expect('saveSession', 'saved', 'academic');
      await _expect('saveSession', 'saved', 'lms');
      await _expect('removeFixture', true);
    case 'restore':
      await _expect('restoreSession', 'restored');
      await _expect('verifyFixture', 'verified');
      await _expect('restoreSession', 'unavailable');
      final writing = _campus.invokeMethod<String>('saveSession', {
        'site': 'lms',
      });
      await _campus.invokeMethod<void>('clear');
      final answer = await writing;
      if (answer != 'unavailable' && answer != 'saved') {
        throw StateError('Unexpected save status at logout');
      }
    case 'clean':
      await _expect('restoreSession', 'empty');
      await _expect('interruptFixture', true);
    case 'recover':
      await _expect('restoreSession', 'unavailable');
      await _campus.invokeMethod<void>('clear');
      await _expect('restoreSession', 'empty');
      await _campus.invokeMethod<void>('clear');
    default:
      throw StateError('Invalid test phase');
  }
}
