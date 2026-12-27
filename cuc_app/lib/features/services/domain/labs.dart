import 'package:cuc_page/core/data/json.dart';

class Laboratory {
  const Laboratory._(this.id, this.name, this.address, this.daily);
  final String id, name, address, daily;
  bool get available => daily == '当日可约';
}

class LabDirectory {
  const LabDirectory._(this.items, this.more);
  final List<Laboratory> items;
  final bool more;

  factory LabDirectory.parse(Json raw, {LabDirectory? previous}) {
    const bad = FormatException('实验室信息无效');
    final items = <Laboratory>[];
    final ids = <String>{};
    for (final row in requireRows(raw['labs'])) {
      final id = field(row['id']),
          name = field(row['name']),
          daily = field(row['daily']);
      if (!RegExp(r'^[0-9]{1,20}$').hasMatch(id) ||
          !ids.add(id) ||
          name.isEmpty ||
          daily.isEmpty) {
        throw bad;
      }
      items.add(Laboratory._(id, name, field(row['address']), daily));
    }
    final more = raw['more'];
    if (more is! bool || more && items.isEmpty) throw bad;
    if (previous != null) {
      if (items.length < previous.items.length ||
          more && items.length == previous.items.length) {
        throw bad;
      }
      for (final (i, lab) in previous.items.indexed) {
        if (items[i].id != lab.id) throw bad;
      }
    }
    return LabDirectory._(List.unmodifiable(items), more);
  }
}
