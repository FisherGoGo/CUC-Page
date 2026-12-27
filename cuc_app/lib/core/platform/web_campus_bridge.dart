import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cuc_page/core/platform/campus_bridge.dart';
import 'package:cuc_page/core/platform/reader_requests.dart';
import 'package:cuc_page/core/platform/reader_result.dart';
import 'package:flutter/services.dart';

class WebCampusBridge implements CampusBridge {
  WebCampusBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('cn.cuchelper/campus');
  final MethodChannel _channel;
  int _epoch = 0;
  static const _sso = 'https://sso.cuc.edu.cn/authserver';
  static const _login = 'https://sso.cuc.edu.cn';
  // Poll the local WebView, not the network. Small responses can be collected
  // immediately, while slow pages settle at the original 320 ms interval.
  static Duration _wait(int attempt) => Duration(
    milliseconds: switch (attempt) {
      0 => 60,
      1 => 120,
      2 => 240,
      _ => 320,
    },
  );

  @override
  Future<SessionResult> restoreSession() async =>
      switch (await _call<String>(_epoch, 'restoreSession')) {
        'restored' => SessionResult.restored,
        'empty' => SessionResult.empty,
        _ => SessionResult.unavailable,
      };

  @override
  Future<SessionResult> saveSession(CampusSite site) async =>
      switch (await _call<String>(_epoch, 'saveSession', {'site': site.name})) {
        'saved' => SessionResult.saved,
        'empty' => SessionResult.empty,
        _ => SessionResult.unavailable,
      };

  @override
  Future<String?> readCache() => _channel.invokeMethod<String>('readCache');
  @override
  Future<void> writeCache(String value) =>
      _channel.invokeMethod<void>('writeCache', {'value': value});
  @override
  Future<void> clear() => _channel.invokeMethod<void>('clear');
  @override
  void cancel() => _epoch++;

  Future<T?> _call<T>(int epoch, String method, [Json? args]) async {
    if (epoch != _epoch) throw SyncIssue.cancelled;
    try {
      final result = await _channel
          .invokeMethod<T>(method, args)
          .timeout(const Duration(seconds: 25));
      if (epoch != _epoch) throw SyncIssue.cancelled;
      return result;
    } on PlatformException catch (error) {
      if (epoch != _epoch) throw SyncIssue.cancelled;
      if (error.code.toLowerCase().contains('origin')) throw SyncIssue.login;
      throw SyncIssue.unavailable;
    } on MissingPluginException {
      throw SyncIssue.unavailable;
    } on TimeoutException {
      throw SyncIssue.timeout;
    }
  }

  Future<void> _navigate(int epoch, String url, bool visible) =>
      _call<void>(epoch, 'navigate', {'url': url, 'visible': visible});

  @override
  Future<void> hide() async {
    try {
      await _call<void>(_epoch, 'show', {'visible': false});
    } on SyncIssue {
      /* No view may have been created. */
    }
  }

  @override
  Future<void> connect(CampusSite site, LoginMode mode) => _enter(site, mode);

  Future<void> _enter(CampusSite site, LoginMode mode, {String? module}) async {
    final epoch = _epoch;
    final interactive = mode == LoginMode.school || mode == LoginMode.wechat;
    final service = Uri.encodeComponent(site.url);
    final cas =
        (interactive || mode == LoginMode.reconnect) &&
        site == CampusSite.primary;
    // Prefer a still-valid local site session before redirecting to SSO.
    final startUrl = mode == LoginMode.silent ? site.landingUrl : site.url;
    var requestQr = cas && mode == LoginMode.wechat;
    await _navigate(
      epoch,
      cas ? '$_sso/login?service=$service' : (module ?? startUrl),
      interactive && !requestQr,
    );
    final elapsed = Stopwatch()..start();
    var shown = interactive && !requestQr;
    var checkNumber = 0;
    while (elapsed.elapsed < Duration(seconds: interactive ? 300 : 25)) {
      final state = await _call<Map>(epoch, 'state');
      if (state?['cancelled'] == true) throw SyncIssue.cancelled;
      if (state?['failed'] == true) throw SyncIssue.network;
      if (state?['ready'] == true) {
        final origin = state?['origin'];
        if (origin == site.origin) {
          if (shown) await _call<void>(epoch, 'show', {'visible': false});
          return;
        }
        if (origin == _login && requestQr) {
          requestQr = false;
          shown = true;
          // The official WeChat page renders and renews the code itself.
          // No QR token, ticket, password or callback URL is read by Dart.
          await _navigate(
            epoch,
            '$_sso/combinedLogin.do?type=weixin&success=$service',
            true,
          );
        } else if (origin == _login &&
            !interactive &&
            elapsed.elapsed > const Duration(seconds: 2)) {
          throw SyncIssue.login;
        }
      }
      await Future<void>.delayed(_wait(checkNumber++));
    }
    throw SyncIssue.timeout;
  }

  // Both native platforms evaluate synchronous expressions. Use a short-lived
  // mailbox in the same document, never a JS-to-native message handler.
  Future<Object?> _eval(int epoch, CampusOrigin site, String expr) async {
    final raw = await _call<String>(epoch, 'eval', {
      'origin': site.origin,
      'script': '(location.origin===${jsonEncode(site.origin)}?($expr):null)',
    });
    if (raw == null || raw == 'null') throw SyncIssue.login;
    final response = await decodeResponse(raw);
    if (_epoch != epoch) throw SyncIssue.cancelled;
    return response;
  }

  @override
  Future<Json> read(CampusPart part) async {
    final epoch = _epoch;
    try {
      return await _read(part);
    } on SyncIssue catch (issue) {
      final module = ReaderRequest.forPart(part).module;
      if (issue != SyncIssue.permission || module == null) {
        rethrow;
      }
      if (epoch != _epoch) throw SyncIssue.cancelled;
      // These official apps load JS and initialize the student's context
      // *after* window.load. NavigationCompleted alone can be seconds early.
      final app = module.name;
      final loaded = module.readyPath;
      final base = '/dtjwapp/sys/$app';
      if (part.site.landing != '$base/*default/index.do') {
        await _enter(
          part.site,
          LoginMode.silent,
          module: '${part.site.origin}$base/*default/index.do',
        );
      }
      final check =
          '''
        performance.getEntriesByType('resource').some(r => {
          const u = new URL(r.name,location.href);
          return u.origin === location.origin && u.pathname === ${jsonEncode(base + loaded)}
            && r.responseEnd > 0;
        })
      ''';
      final wait = Stopwatch()..start();
      var attempt = 0;
      while (wait.elapsed < const Duration(seconds: 15)) {
        if (await _eval(epoch, part.site, check) == true) break;
        await Future<void>.delayed(_wait(attempt++));
      }
      if (_epoch != epoch) throw SyncIssue.cancelled;
      try {
        return await _read(part);
      } on SyncIssue catch (retry) {
        if (retry != SyncIssue.permission || epoch != _epoch) rethrow;
        // Only acknowledge the sole already active undergraduate identity.
        // Confirming is part of the school's application session bootstrap.
        final result = await _execute(part, ReaderRequest.confirmation(app));
        if (result['confirmed'] != true) throw SyncIssue.student;
        if (_epoch != epoch) throw SyncIssue.cancelled;
        return _read(part);
      }
    }
  }

  Future<Json> _read(CampusPart part) =>
      _execute(part, ReaderRequest.expression(part));

  @override
  Future<Json> group(String plan, String id, int page) =>
      _execute(CampusPart.audit, ReaderRequest.group(plan, id, page));

  @override
  Future<Json> bulletins({required bool platform, required int page}) =>
      _execute(
        CampusPart.tasks,
        ReaderRequest.bulletins(platform: platform, page: page),
      );

  @override
  Future<Json> learning(String courseId) =>
      _execute(CampusPart.tasks, ReaderRequest.learning(courseId));

  @override
  Future<Json> taskDetail(String courseId, String id, {required bool quiz}) =>
      _execute(
        CampusPart.tasks,
        ReaderRequest.taskDetail(courseId, id, quiz: quiz),
      );

  @override
  Future<void> openActivity(String courseId, String activityId) => _call<void>(
    _epoch,
    'openActivity',
    {'courseId': courseId, 'activityId': activityId},
  );

  @override
  Future<void> openService(SchoolService service, {String? labId}) =>
      _call<void>(_epoch, 'openService', {
        'service': service.name,
        'labId': ?labId,
      });

  // Follow the public portal link each time. The school handles all CAS
  // redirects. Never run a reader on a login page or store a service ticket.
  Future<void> _visitService(
    int epoch,
    SchoolService service,
    String url,
  ) async {
    await _navigate(epoch, url, false);
    final elapsed = Stopwatch()..start();
    var attempt = 0;
    while (elapsed.elapsed < const Duration(seconds: 25)) {
      final state = await _call<Map>(epoch, 'state');
      if (state?['cancelled'] == true) throw SyncIssue.cancelled;
      if (state?['failed'] == true) throw SyncIssue.network;
      if (state?['ready'] == true) {
        if (state?['origin'] == service.origin) return;
        if (state?['origin'] == _login &&
            elapsed.elapsed > const Duration(seconds: 4)) {
          throw SyncIssue.login;
        }
      }
      await Future<void>.delayed(_wait(attempt++));
    }
    throw SyncIssue.timeout;
  }

  @override
  Future<Json> lookup(ServiceQuery query) async {
    final epoch = _epoch;
    final service = query.service;
    final options = query.options;
    if (service.linkOnly) throw SyncIssue.permission;
    final next = service == SchoolService.labs && options['previous'] != 0;
    if (next) {
      final state = await _call<Map>(epoch, 'state');
      if (state?['ready'] != true || state?['origin'] != service.origin) {
        throw SyncIssue.stale;
      }
    } else {
      await _visitService(epoch, service, service.portalUrl);
      final path = switch (options['part']) {
        'labs' => '/App/model/LabOpen/lablist.html',
        'transactions' => '/servicehall/ykt/query?code=5',
        _ => null,
      };
      if (path != null) {
        await _visitService(epoch, service, service.origin + path);
      }
    }
    if (epoch != _epoch) throw SyncIssue.cancelled;
    try {
      return await _runReader(
        service,
        ReaderRequest.service(options),
        service == SchoolService.rooms || options['complete'] == true
            ? const Duration(seconds: 90)
            : const Duration(seconds: 35),
      );
    } finally {
      // Remove the rendered card page from the private WebView before its
      // next interactive use. No changes are made to the campus account.
      if (service == SchoolService.card && epoch == _epoch) {
        try {
          await _eval(
            epoch,
            service,
            '(()=>{document.body?.replaceChildren();return true})()',
          );
        } on SyncIssue {
          // A redirect or sign-out already replaced the document.
        }
      }
    }
  }

  Future<Json> _execute(CampusPart part, String call) =>
      _runReader(part.site, call, ReaderRequest.forPart(part).timeout);

  Future<Json> _runReader(
    CampusOrigin site,
    String call,
    Duration timeout,
  ) async {
    final epoch = _epoch;
    final key = jsonEncode('__cuc_${Random.secure().nextInt(1 << 31)}_$epoch');
    final start =
        '''
      (() => {
        const job = {pending:true};
        Object.defineProperty(window, $key, {value:job,configurable:true});
        job.timer=setTimeout(()=>{if(window[$key]===job) delete window[$key]},${timeout.inMilliseconds + 2000});
        ($call).then(value=>{job.value=value;job.pending=false},
          e=>{job.error=String(e?.message||'').split(' ')[0];job.pending=false});
        return true;
      })()
    ''';
    final poll =
        '''
      (() => {
        const job=window[$key];
        if(!job) return null;
        if(job.pending) return false;
        clearTimeout(job.timer);
        delete window[$key];
        return job.error===undefined ? {value:job.value} : {error:job.error.slice(0,40)};
      })()
    ''';
    if (await _eval(epoch, site, start) != true) {
      throw SyncIssue.incomplete;
    }
    final elapsed = Stopwatch()..start();
    var attempt = 0;
    while (elapsed.elapsed < timeout) {
      await Future<void>.delayed(_wait(attempt++));
      final result = await _eval(epoch, site, poll);
      if (result != false) return readerResult(result);
    }
    await _eval(epoch, site, 'delete window[$key]');
    throw SyncIssue.timeout;
  }
}
