import 'dart:convert';

import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/sync/contracts.dart';

/// Immutable by ownership once accepted by Dataset. A local check mark
/// reuses the already encoded class list instead of traversing it again.
final class SavedPart {
  SavedPart(DateTime at, this.value) : at = at.toUtc();
  final DateTime at;
  final Json value;
  late final String body = jsonEncode(value);
  late final String encoded =
      '{"at":${jsonEncode(at.toIso8601String())},"value":$body}';

  static SavedPart? parse(Object? raw) {
    if (raw case {'at': final String stamp, 'value': final Json value}) {
      final at = DateTime.tryParse(stamp);
      if (at != null) return SavedPart(at, value);
    }
    return null;
  }
}

/// The v0.6.1 top-level fields stay intact. Older clients ignore the optional
/// previous versions and retry list. All copies stay inside the same encrypted
/// envelope, so clearing a profile also removes recovery data.
final class CacheFrame {
  CacheFrame({
    required this.records,
    required this.handled,
    required this.alerts,
    this.previous = const {},
    this.invalid = const {},
    this.retry = const {},
  });
  final Map<CampusPart, SavedPart> records, previous;
  final Set<String> handled;
  final Map<String, String> alerts;
  final Set<CampusPart> invalid, retry;
  static const schema = 'campus/1';
  static const _portableLimit = 16 * 1024 * 1024;

  // Concatenate only trusted field names and complete JSON values produced
  // by jsonEncode. Never interpolate response data or user strings directly.
  String encode({int byteLimit = _portableLimit}) {
    String fields(Map<CampusPart, SavedPart> parts) => parts.entries
        .map((e) => '"${e.key.name}":${e.value.encoded}')
        .join(',');
    final primary = [
      '"schema":${jsonEncode(schema)}',
      '"handled":${jsonEncode(handled.toList())}',
      '"alerts":${jsonEncode(alerts)}',
      if (retry.isNotEmpty)
        '"retry":${jsonEncode(retry.map((part) => part.name).toList())}',
      if (records.isNotEmpty) fields(records),
    ].join(',');
    if (previous.isNotEmpty) {
      final full = '{$primary,"previous":{${fields(previous)}}}';
      if (full.length * 3 <= byteLimit ||
          utf8.encode(full).length <= byteLimit) {
        return full;
      }
    }
    // Never let an optional history entry prevent the newest data being saved.
    return '{$primary}';
  }

  factory CacheFrame.decode(String raw) {
    final data = jsonDecode(raw);
    if (data is! Json || data['schema'] != schema) {
      throw const FormatException('缓存版本不匹配');
    }
    final handled = data['handled'];
    final alerts = data['alerts'];
    final fallback = data['previous'];
    final retry = data['retry'];
    final records = <CampusPart, SavedPart>{},
        previous = <CampusPart, SavedPart>{};
    final invalid = <CampusPart>{};
    for (final part in CampusPart.values) {
      final saved = data[part.name];
      final record = SavedPart.parse(saved);
      if (record != null) {
        records[part] = record;
      } else if (saved != null) {
        invalid.add(part);
      }
      if (fallback is Json) {
        final old = SavedPart.parse(fallback[part.name]);
        if (old != null) previous[part] = old;
      }
    }
    return CacheFrame(
      records: records,
      previous: previous,
      invalid: invalid,
      retry: {
        if (retry is List)
          for (final part in CampusPart.values)
            if (retry.contains(part.name)) part,
      },
      handled: handled is List ? handled.whereType<String>().toSet() : {},
      alerts: {
        if (alerts is Json)
          for (final e in alerts.entries)
            if (e.value is String) e.key: e.value as String,
      },
    );
  }
}
