final _coursePattern = RegExp(r'^([0-9A-Za-z]+-)(.+)$');
(String, String) splitTitle(String s) {
  final m = _coursePattern.firstMatch(s);
  return m == null ? ('', s) : (m[1]!, m[2]!);
}

String shortTitle(String s) =>
    splitTitle(s).$2.replaceFirst(RegExp(r'\[[^\]]+\]$'), '');

/// Keep the school's title for display and identity. These terms only affect
/// search, where typed abbreviations can match more than one course.
String courseSearchTerms(String name) => [
  name,
  for (final entry in const {
    '计算机网络': '计网',
    '数字图像处理': '数图 DIP',
    '计算机图形学': '计图 CG',
    '自然语言处理': 'NLP',
    '自然语言理解': 'NLP',
    '操作系统': 'OS',
    '高等数学': '高数',
    '线性代数': '线代',
    '大学英语': '大英',
    '大学物理': '大物',
    '计算机组成原理': '计组',
    '人工智能': 'AI',
    '机器学习': 'ML',
    '数据库系统': '数据库',
  }.entries)
    if (name.contains(entry.key)) entry.value,
].join(' ');
