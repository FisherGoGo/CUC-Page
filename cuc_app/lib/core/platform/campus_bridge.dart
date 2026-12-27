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
  Future<Json> taskDetail(String courseId, String id, {required bool quiz});
  Future<Json> bulletins({required bool platform, required int page});
  Future<Json> learning(String courseId);
  Future<Json> lookup(ServiceQuery query);
}

/// Only these read-only tools have scripts. Grades and venue bookings always
/// stay on the school's own page. Callers cannot supply a URL or account ID.
final class ServiceQuery {
  ServiceQuery.rooms(String date)
    : service = SchoolService.rooms,
      options = Map.unmodifiable({'part': 'rooms', 'date': date});
  ServiceQuery.labs(String keyword, int previous)
    : service = SchoolService.labs,
      options = Map.unmodifiable({
        'part': 'labs',
        'keyword': keyword,
        'previous': previous,
      });
  const ServiceQuery.balance()
    : service = SchoolService.card,
      options = const {'part': 'balance'};
  ServiceQuery.transactions({int days = 7, bool complete = false})
    : service = SchoolService.card,
      options = Map.unmodifiable({
        'part': 'transactions',
        'days': days,
        'complete': complete,
      });
  final SchoolService service;
  final Map<String, Object> options;
}

/// All platform operations share one profile and one cancellation boundary.
abstract interface class CampusBridge
    implements CachePort, SessionPort, ReaderPort {
  Future<void> clear();
  void cancel();
  Future<void> hide();
  Future<void> openActivity(String courseId, String activityId);
  Future<void> openService(SchoolService service, {String? labId});
}
