import 'package:cuc_page/core/data/json.dart';
import 'package:cuc_page/core/time/beijing.dart';
import 'package:cuc_page/core/time/calendar.dart';

const _invalid = FormatException('校园卡信息无效');
String yuan(int cents) {
  final sign = cents < 0 ? '−' : '';
  return '$sign¥${cents.abs() ~/ 100}.${(cents.abs() % 100).toString().padLeft(2, '0')}';
}

int _amount(Json data) {
  final value = data['cents'];
  if (value is! int) throw _invalid;
  return value;
}

class CardBalance {
  const CardBalance._(this.cents, this.status);
  final int cents;
  final String status;
  factory CardBalance.parse(Json row) =>
      CardBalance._(_amount(row), field(row['status']));
}

typedef CardEntry = ({String merchant, String event, int cents, DateTime at});

enum CardPeriod {
  today(1, '今天'),
  week(7, '近 7 天'),
  month(30, '近 30 天');

  const CardPeriod(this.days, this.label);
  final int days;
  final String label;
}

class CardTransactions {
  const CardTransactions._(
    this.start,
    this.end,
    this.total,
    this.items,
    this.canExpand,
  );
  final int start, end, total;
  final List<CardEntry> items;
  final bool canExpand;

  /// Never suggest that a partial page represents the entire date range.
  ({int incoming, int outgoing})? get totals {
    if (items.isEmpty || items.length != total) return null;
    var incoming = 0, outgoing = 0;
    for (final item in items) {
      if (item.cents < 0) {
        outgoing -= item.cents;
      } else {
        incoming += item.cents;
      }
    }
    return (incoming: incoming, outgoing: outgoing);
  }

  factory CardTransactions.parse(Json data, {CardPeriod? period}) {
    int day(String key) {
      final time = schoolTimestamp('${field(data[key])}T00:00:00');
      if (time == null) throw _invalid;
      return dayIndex(time);
    }

    final start = day('start'), end = day('end'), total = data['total'];
    final items = <CardEntry>[];
    for (final item in requireRows(data['items'])) {
      final at = schoolTimestamp(item['time']);
      final merchant = field(item['merchant']), event = field(item['event']);
      if (at == null ||
          merchant.isEmpty ||
          event.isEmpty ||
          dayIndex(at) < start ||
          dayIndex(at) > end) {
        throw _invalid;
      }
      items.add((
        merchant: merchant,
        event: event,
        cents: _amount(item),
        at: at,
      ));
    }
    if (end < start ||
        period != null && end - start + 1 != period.days ||
        total is! int ||
        total < items.length ||
        total > 0 && items.isEmpty) {
      throw _invalid;
    }
    return CardTransactions._(
      start,
      end,
      total,
      List.unmodifiable(items),
      data['canExpand'] == true && items.length < total,
    );
  }
}
