import 'dart:convert';
import 'dart:typed_data';

typedef _Row = Map<String, dynamic>;

String? _text(Object? value) => switch (value) {
  String s when s.trim().isNotEmpty => s.trim(),
  int n => n.toString(),
  _ => null,
};

num? _metric(Object? value, {bool count = false}) {
  if (value is! num || !value.isFinite || value < 0) return null;
  if (count && value % 1 != 0) return null;
  return value;
}

List<int> _indexes(Object? value, int length) {
  if (value is! List || value.any((i) => i is! int || i < 0 || i >= length)) {
    throw const FormatException('课程组索引无效');
  }
  return List<int>.unmodifiable(value);
}

class AuditRule {
  AuditRule._(_Row rule)
    : description = _text(rule['XDYQ']),
      type = _text(rule['KZLXDM_DISPLAY']),
      minimumCourses = _metric(rule['ZSXDMS'], count: true),
      minimumCredits = _metric(rule['ZSXDXF']),
      maximumCredits = _metric(rule['ZDXDXF']),
      minimumGroups = _metric(rule['ZSWCKZS'], count: true);

  final String? description, type;
  final num? minimumCourses, minimumCredits, maximumCredits, minimumGroups;
}

enum AuditStatus {
  incomplete('未达标'),
  unknown('待核对'),
  completed('已达标');

  const AuditStatus(this.label);
  final String label;
}

class AuditNode {
  AuditNode._(_Row row, int length)
    : name = _text(row['KZM']) ?? '课程组名称未提供',
      type = _text(row['KCXZDM_DISPLAY']),
      code = _text(row['KZH']),
      parentCode = _text(row['FKZH']),
      result = switch (row['SFTG']) {
        '1' => AuditStatus.completed,
        '0' => AuditStatus.incomplete,
        _ => AuditStatus.unknown,
      },
      requiredCredits = _metric(row['YQXF']),
      earnedCredits = _metric(row['WCXF']),
      requiredGroups = _metric(row['YQWCKZS'], count: true),
      completedGroups = _metric(row['WCKZS'], count: true),
      requiredCourses = _metric(row['YQMS'], count: true),
      completedCourses = _metric(row['WCMS'], count: true),
      rule = row['rule'] is _Row ? AuditRule._(row['rule']) : null,
      hasIssues = row['issues'] is List && (row['issues'] as List).isNotEmpty,
      children = _indexes(row['childIndexes'], length);

  final String name;
  final AuditStatus result;
  String get status => result.label;
  final String? type, code, parentCode;
  final num? requiredCredits, earnedCredits, requiredGroups, completedGroups;
  final num? requiredCourses, completedCourses;
  final AuditRule? rule;
  final bool hasIssues;
  final List<int> children;
}

/// Read only the fields used on this route. Never sum parents and children,
/// or use the selection semester to infer the currently enrolled credits.
class AuditSnapshot {
  AuditSnapshot._(_Row row, this.nodes, this.roots)
    : plan = _text(row['plan']) ?? '方案名称未提供',
      year = _text(row['year']),
      planType = _text(row['planType']),
      term = _text(row['term']),
      selectionTerm = _text(row['selectionTerm']),
      needed = _metric(row['needed']),
      earned = _metric(row['earned']),
      enrolled = _metric(row['enrolled']),
      remaining = _metric(row['remaining']),
      differs = row['planValueDiffers'] == true,
      hasWarnings =
          row['warnings'] is List && (row['warnings'] as List).isNotEmpty;

  final String plan;
  final String? year, planType, term, selectionTerm;
  final num? needed, earned, enrolled, remaining;
  final bool differs, hasWarnings;
  final List<AuditNode> nodes;
  final List<int> roots;

  factory AuditSnapshot.parse(List<int> bytes) {
    if (bytes.length > 8 * 1024 * 1024) throw const FormatException('文件过大');
    final row = jsonDecode(utf8.decode(bytes));
    return AuditSnapshot.fromJson(row);
  }

  factory AuditSnapshot.fromJson(Object? row) {
    if (row is! _Row || row['schema'] != 'cuc-audit/1') {
      throw const FormatException('学业文件版本不匹配');
    }
    final rows = row['groups'];
    if (rows is! List || rows.any((g) => g is! _Row)) {
      throw const FormatException('课程组格式无效');
    }
    final nodes = [for (final entry in rows) AuditNode._(entry, rows.length)];
    final roots = _indexes(row['roots'], nodes.length);

    // The exported indices deliberately disambiguate duplicated group codes.
    // Validate a complete forest, without recursion or trusting depth fields.
    final seen = Uint8List(nodes.length);
    final stack = [...roots];
    int visited = 0;
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      if (seen[i] != 0) throw const FormatException('课程组重复或循环引用');
      seen[i] = 1;
      visited++;
      stack.addAll(nodes[i].children);
    }
    if (visited != nodes.length) throw const FormatException('课程组层级不完整');
    return AuditSnapshot._(row, List.unmodifiable(nodes), roots);
  }
}
