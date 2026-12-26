final _coursePattern = RegExp(r'^([0-9A-Za-z]+-)(.+)$');
(String, String) splitTitle(String s) {
  final m = _coursePattern.firstMatch(s);
  return m == null ? ('', s) : (m[1]!, m[2]!);
}

String shortTitle(String s) =>
    splitTitle(s).$2.replaceFirst(RegExp(r'\[[^\]]+\]$'), '');
