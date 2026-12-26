typedef Json = Map<String, dynamic>;

String field(Object? v, [String empty = '']) {
  final s = v is String || v is num ? '$v'.trim() : '';
  return s.isEmpty ? empty : s;
}

/// A missing or malformed collection must never masquerade as an empty one.
List<Json> requireRows(Object? value) {
  if (value is! List || value.any((e) => e is! Json)) {
    throw const FormatException('校园数据列表无效');
  }
  return value.cast<Json>();
}

bool hasWarnings(Json data) =>
    data['warnings'] is List && (data['warnings'] as List).isNotEmpty;
