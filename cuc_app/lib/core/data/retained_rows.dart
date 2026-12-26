import 'package:cuc_page/core/data/json.dart';

const historyRetention = Duration(days: 7);

DateTime? retainedAt(Json data, String key) =>
    DateTime.tryParse(field(data['${key}CachedAt']))?.toUtc();

/// Only explicitly whitelisted lists can be carried across transient errors.
/// Never fill a confirmed empty list, access denial or a structural mismatch.
/// The original timestamp travels with the list through repeated failures.
Json retainRows({
  required Json current,
  required Json? previous,
  required String key,
  required DateTime? lastRead,
  required DateTime now,
  bool Function(Json row)? include,
}) {
  final marker = '${key}CachedAt';
  final stored = current.containsKey(marker);
  if (!stored && current[key] != null) return current;
  final warnings = current['warnings'];
  final transient =
      warnings is List &&
      warnings.any(
        (v) =>
            v is String &&
            v.startsWith('$key ') &&
            RegExp(r'^(HTTP_5\d\d|HTTP_408|READ_FAILED)$')
                .hasMatch(v.substring(key.length + 1)),
      );
  final source = stored ? current : previous;
  final at = source != null && source.containsKey(marker)
      ? retainedAt(source, key)
      : lastRead?.toUtc();
  final age = at == null ? null : now.toUtc().difference(at);
  final rows = source?[key];
  if (transient &&
      age != null &&
      !age.isNegative &&
      age <= historyRetention &&
      rows is List &&
      rows.isNotEmpty &&
      rows.every((r) => r is Json)) {
    final kept = include == null
        ? rows
        : rows.cast<Json>().where(include).toList();
    if (kept.isNotEmpty) {
      return {...current, key: kept, marker: at!.toIso8601String()};
    }
  }
  if (!stored) return current;
  return {...current, key: null}..remove(marker);
}
