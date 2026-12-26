import 'package:cuc_page/core/platform/campus_bridge.dart';

/// Keep OS persistence feedback separate from web login status. A failed
/// checkpoint does not invalidate a working WebView session.
final class DeviceSessions {
  DeviceSessions(this._port);
  final SessionPort _port;
  final _writes = <CampusSite, SessionResult>{};
  SessionResult? _read;
  int _profile = 0;

  void clear() {
    _profile++;
    _writes.clear();
    _read = null;
  }

  SessionResult? get status {
    if (_writes.isEmpty) return _read;
    if (_writes.containsValue(SessionResult.unavailable)) {
      return SessionResult.unavailable;
    }
    if (_writes.containsValue(SessionResult.saved)) return SessionResult.saved;
    return SessionResult.empty;
  }

  Future<void> restore() => _attempt(null);
  Future<void> save(CampusSite site) => _attempt(site);
  Future<void> _attempt(CampusSite? site) async {
    final profile = _profile;
    SessionResult result = SessionResult.unavailable;
    try {
      result = await (site == null
          ? _port.restoreSession()
          : _port.saveSession(site));
    } on SyncIssue catch (issue) {
      // A timed-out restoration could still complete on the native thread.
      // Do not race a fresh navigation against it.
      if (issue == SyncIssue.timeout && site == null) rethrow;
    } catch (_) {
      // Do not surface platform exception details to the UI or logs.
    }
    if (profile != _profile) return;
    if (site == null) {
      _read = result;
    } else {
      _writes[site] = result;
    }
  }
}
