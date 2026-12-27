import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/data/retained_rows.dart';
import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/time/calendar.dart';

/// Preserve the school's human-readable time even when it contains no clock.
final class ExamEntry {
  ExamEntry._(Json row, {required this.pending, this.cachedAt})
    : title = field(row['KCM'], field(row['KCH'], '未命名考试')),
      code = field(row['KCH']),
      batch = field(row['KSMC']),
      dateLabel = field(row['KSRQ']),
      timeLabel = field(row['KSSJMS']),
      room = [
        field(row['JXLDM_DISPLAY']),
        field(row['JASMC']),
      ].where((v) => v.isNotEmpty).join(' '),
      seat = field(row['ZWH']),
      info = joined([
        field(row['KSMC']),
        field(row['KSLXDM_DISPLAY']),
        field(row['KSFSDM_DISPLAY']),
        field(row['TSYYDM_DISPLAY']),
      ]);

  final String code, title, batch, dateLabel, timeLabel, room, seat, info;
  final bool pending;
  final DateTime? cachedAt;
  late final int? day = _day(dateLabel);
  late final int? start = _start(timeLabel);
  late final int? end = _end(timeLabel, start);
  String get when => pending
      ? (cachedAt == null ? '等待教务安排' : '待排 · 上次记录')
      : joined([dateLabel, timeLabel]);
  String get summary =>
      joined([timeLabel, room, if (seat.isNotEmpty) '座位 $seat']);
  String get identity => 'exam/${code.isEmpty ? title : code}/$batch';

  static int? _day(String raw) {
    final date = raw.split(RegExp('[ T]')).first;
    final parsed = DateTime.tryParse('${date}T00:00:00Z');
    if (parsed == null || parsed.toIso8601String().split('T').first != date) {
      return null;
    }
    return dayIndex(parsed);
  }

  static int? _start(String raw) {
    final match = RegExp(r'(?:^|[^0-9])([01]?\d|2[0-3])[:：]([0-5]\d)(?!\d)')
        .firstMatch(raw);
    if (match == null) return null;
    return int.parse(match[1]!) * 60 + int.parse(match[2]!);
  }

  static int? _end(String raw, int? begin) {
    if (begin == null) return null;
    final span = RegExp(
      r'[0-9]:[0-5]\d\s*[-–—~～至]\s*([01]?\d|2[0-3]):([0-5]\d)(?!\d)',
    ).firstMatch(raw.replaceAll('：', ':'));
    if (span == null) return null;
    final value = int.parse(span[1]!) * 60 + int.parse(span[2]!);
    return value > begin ? value : null;
  }

  static int _compare(ExamEntry a, ExamEntry b) {
    final byDay = (a.day ?? 9999999).compareTo(b.day ?? 9999999);
    if (byDay != 0) return byDay;
    final byTime = (a.start ?? 1440).compareTo(b.start ?? 1440);
    return byTime != 0 ? byTime : a.title.compareTo(b.title);
  }
}

final class ExamSchedule {
  const ExamSchedule._(
    this.term,
    this.scheduled,
    this.pending,
    this.hasWarnings,
  );
  final String term;
  final List<ExamEntry> scheduled;

  /// Null is unknown. An empty list means the server confirmed there are none.
  final List<ExamEntry>? pending;
  final bool hasWarnings;

  bool get partial => hasWarnings || pending == null;

  factory ExamSchedule.fromJson(Json data) {
    final term = data['term'];
    final list =
        requireRows(data['exams'])
            .map((r) => ExamEntry._(r, pending: false))
            .toList()
          ..sort(ExamEntry._compare);
    final waiting = data['pendingExams'];
    final cachedAt = retainedAt(data, 'pendingExams');
    return ExamSchedule._(
      field(term is Map ? term['id'] : term),
      List.unmodifiable(list),
      waiting == null
          ? null
          : List.unmodifiable(
              requireRows(
                waiting,
              ).map((r) => ExamEntry._(r, pending: true, cachedAt: cachedAt)),
            ),
      data['warnings'] is List && (data['warnings'] as List).isNotEmpty,
    );
  }
}
