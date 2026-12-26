import 'dart:async';
import 'dart:isolate';

import 'package:cuc_page/core/platform/campus_bridge.dart';
import 'package:cuc_page/core/storage/cache_frame.dart';

export 'package:cuc_page/core/storage/cache_frame.dart';

Future<CacheFrame> _decodeLargeFrame(String raw) =>
    Isolate.run(() => CacheFrame.decode(raw));

/// Reads and writes account data through the native encrypted store.
/// Invalidate on sign-out, never on a new refresh: a queued local change must
/// survive a failed refresh. Native clear serializes with already issued writes.
final class CampusCache {
  CampusCache(this._port);
  final CachePort _port;
  bool _writing = false;
  _Write? _pending;
  int _profile = 0;

  void invalidate() {
    _profile++;
    _pending?.result.complete(false);
    _pending = null;
  }

  Future<CacheFrame?> read() async {
    final profile = _profile;
    final raw = await _port.readCache();
    if (raw == null || profile != _profile) return null;
    final frame = raw.length >= 128 * 1024
        ? await _decodeLargeFrame(raw)
        : CacheFrame.decode(raw);
    return profile == _profile ? frame : null;
  }

  /// One native write and at most one waiting write. Rapid local edits share
  /// the waiting result and only serialize the most recent snapshot.
  Future<bool> write(CacheFrame Function() snapshot) {
    final pending = _pending;
    if (pending != null) {
      pending.snapshot = snapshot;
      return pending.result.future;
    }
    final request = _Write(snapshot, _profile);
    if (_writing) {
      _pending = request;
    } else {
      unawaited(_drain(request));
    }
    return request.result.future;
  }

  Future<void> _drain(_Write request) async {
    _writing = true;
    while (true) {
      try {
        await _port.writeCache(request.snapshot().encode());
        request.result.complete(request.profile == _profile);
      } catch (_) {
        if (request.profile == _profile) {
          request.result.completeError(SyncIssue.storage);
        } else {
          request.result.complete(false);
        }
      }
      final next = _pending;
      if (next == null) break;
      _pending = null;
      request = next;
    }
    _writing = false;
  }
}

final class _Write {
  _Write(this.snapshot, this.profile);
  CacheFrame Function() snapshot;
  final int profile;
  final result = Completer<bool>();
}
