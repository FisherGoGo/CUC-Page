import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/sync/contracts.dart';

export 'package:cuc_page/core/data/json.dart';
export 'package:cuc_page/core/sync/contracts.dart';

abstract interface class CachePort {
  Future<String?> readCache();
  Future<void> writeCache(String value);
}

abstract interface class SessionPort {
  Future<SessionResult> restoreSession();
  Future<SessionResult> saveSession(CampusSite site);
}

abstract interface class ReaderPort {
  Future<void> connect(CampusSite site, LoginMode mode);
  Future<Json> read(CampusPart part);
  Future<Json> group(String plan, String id, int page);
}

/// All platform operations share one profile and one cancellation boundary.
abstract interface class CampusBridge
    implements CachePort, SessionPort, ReaderPort {
  Future<void> clear();
  void cancel();
  Future<void> hide();
}
