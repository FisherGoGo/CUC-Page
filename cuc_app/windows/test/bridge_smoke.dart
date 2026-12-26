// Build and run with these commands from the Flutter project in cmd.exe.
// flutter build windows --debug --no-pub -t windows/test/bridge_smoke.dart
// set "CUC_BRIDGE_SMOKE=1"
// set "CUC_BRIDGE_QR_CHECK=1"
// build\windows\x64\runner\Debug\CUC-Page.exe
// Only the debug runner with this flag selects the separate DebugSmoke folder.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cuc_page/core/platform/campus_bridge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const _channel = MethodChannel('cn.cuchelper/campus');

Future<void> main() async {
  if (!kDebugMode || Platform.environment['CUC_BRIDGE_SMOKE'] != '1') exit(2);
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  try {
    await _check().timeout(const Duration(minutes: 2));
    stdout.writeln('bridge OK');
    exit(0);
  } catch (error) {
    stderr.writeln('bridge failed: ${error.runtimeType}');
    if (error is PlatformException) stderr.writeln(error.code);
    exit(1);
  }
}

Future<void> _reject(String method, Map<String, String> args) async {
  try {
    await _channel.invokeMethod<void>(method, args);
  } on PlatformException {
    return;
  }
  throw StateError('Expected rejection');
}

Future<void> _check() async {
  final marker = '{"sample":"合成排课😀","body":"${'x' * 64000}"}';
  await _channel.invokeMethod<void>('writeCache', {'value': marker});
  if (await _channel.invokeMethod<String>('readCache') != marker) {
    throw StateError('Cache read failed');
  }
  stdout.writeln('DPAPI cache round trip OK');
  for (final url in [
    'http://i.cuc.edu.cn/',
    'https://i.cuc.edu.cn.example.org/',
    'https://i.cuc.edu.cn@example.org/',
    'file:///example',
  ]) {
    await _reject('navigate', {'url': url});
  }
  await _reject('eval', {'origin': 'https://sso.cuc.edu.cn', 'script': '1'});
  stdout.writeln('origin checks OK');
  await _channel.invokeMethod<void>('clear');
  if (await _channel.invokeMethod<String>('readCache') != null) {
    throw StateError('Cache survived clear');
  }
  stdout.writeln('WebView2 creation + profile clear OK');
  final service = Uri.encodeComponent(CampusSite.academic.url);
  await _channel.invokeMethod<void>('navigate', {
    'url': 'https://sso.cuc.edu.cn/authserver/login?service=$service',
    'visible': false,
  });
  final origin = await _wait();
  if (origin != 'https://sso.cuc.edu.cn') throw StateError('Unexpected page');
  await _reject('eval', {'origin': origin, 'script': '1'});
  stdout.writeln('official login page loaded, no login attempted');
  if (Platform.environment['CUC_BRIDGE_QR_CHECK'] == '1') {
    try {
      await _channel.invokeMethod<void>('navigate', {
        'url':
            'https://sso.cuc.edu.cn/authserver/combinedLogin.do?type=weixin&success=$service',
        'visible': false,
      });
      final page = await _wait();
      stdout.writeln('official QR navigation origin $page');
      if (!{
        'https://sso.cuc.edu.cn',
        'https://open.weixin.qq.com',
        'https://login.weixin.qq.com',
      }.contains(page)) {
        throw StateError('Unexpected QR site');
      }
      await _reject('eval', {'origin': page, 'script': '1'});
    } finally {
      await _channel.invokeMethod<void>('clear');
    }
  }
  await _channel.invokeMethod<void>('navigate', {
    'url': 'https://courses.cuc.edu.cn/',
    'visible': false,
  });
  final site = await _wait();
  if (site == 'https://courses.cuc.edu.cn') {
    final raw = await _channel.invokeMethod<String>('eval', {
      'origin': site,
      'script': '"合成😀".repeat(12000)',
    });
    if (raw == null || jsonDecode(raw) != '合成😀' * 12000) {
      throw StateError('Unexpected eval response');
    }
    stdout.writeln('UTF-8 script round trip >32K OK');
  } else {
    stdout.writeln('courses redirected to login; script test skipped');
  }
  await _channel.invokeMethod<void>('clear');
}

Future<String> _wait() async {
  for (int attempt = 0; attempt < 160; attempt++) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final state = (await _channel.invokeMapMethod<String, Object>('state'))!;
    if (state['failed'] == true) throw StateError('Navigation failed');
    if (state['ready'] == true) return state['origin'] as String;
  }
  throw TimeoutException('Navigation timeout');
}
