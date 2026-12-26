import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/storage/cache_frame.dart';

/// An adapter can return a corrected cache payload (e.g. a locally retained
/// semester) alongside an immutable model, partial status and change notices.
final class Projection<T extends Object> {
  const Projection(
    this.value, {
    this.partial = false,
    this.cacheOverride,
    this.changes = const {},
    this.resetAlerts = false,
  });
  final T value;
  final bool partial, resetAlerts;
  final Json? cacheOverride;
  final Map<String, String> changes;
}

typedef ReadContext<T extends Object> = ({
  T? previous,
  Json? saved,
  DateTime? lastRead,
  DateTime instant,
  int today,
});

typedef Project<T extends Object> = Projection<T> Function(
  Json raw,
  ReadContext<T> context,
);

/// Commit only after the entire new section has parsed. The in-memory model
/// and its wire-format cache entry always describe the same accepted read.
final class Dataset<T extends Object> {
  Dataset(this._project);
  final Project<T> _project;
  T? _value;
  SavedPart? _record;
  T? get value => _value;
  SavedPart? get record => _record;

  Projection<T> accept(Json raw, DateTime at, int today, {DateTime? instant}) {
    final next = _project(raw, (
      previous: _value,
      saved: _record?.value,
      lastRead: _record?.at,
      instant: instant ?? at,
      today: today,
    ));
    _record = SavedPart(at, next.cacheOverride ?? raw);
    _value = next.value;
    return next;
  }

  void clear() {
    _record = null;
    _value = null;
  }
}
