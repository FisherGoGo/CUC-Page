import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cuc_page/features/academic/application/group_explorer.dart';
import 'package:cuc_page/features/academic/domain/audit_snapshot.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:flutter_test/flutter_test.dart';

const _rule = '叙事模块至少修读三门课程，声音模块至少修读一门课程。跨方向工作坊须经指导教师确认，不可同时计入两个模块。';

Uint8List _bytes(Object value) =>
    Uint8List.fromList(utf8.encode(jsonEncode(value)));

Map<String, dynamic> _minor() => {
  'schema': 'cuc-audit/1',
  'plan': '声音设计辅修方案',
  'year': 2025,
  'planType': '辅修',
  'term': '2026-1',
  'selectionTerm': '2026-2',
  'needed': 28.5,
  'earned': 12.5,
  'enrolled': 0,
  'remaining': 16,
  'groups': [
    {
      'KZH': '04',
      'FKZH': '00',
      'KZM': '声音创作',
      'YQXF': 8.5,
      'WCXF': 9,
      'SFTG': '1',
      'childIndexes': [],
    },
    {
      'KZH': '03',
      'FKZH': '00',
      'KZM': '叙事工作坊',
      'YQXF': 20,
      'WCXF': 3.5,
      'YQMS': 4,
      'WCMS': 1,
      'SFTG': '0',
      'childIndexes': [],
      'rule': {
        'XDYQ': _rule,
        'ZSXDMS': 4,
        'ZSXDXF': 20,
        'ZDXDXF': 24.5,
        'KZLXDM_DISPLAY': '跨模块选修',
      },
    },
    {
      'KZH': '00',
      'KZM': '专业方向',
      'KCXZDM_DISPLAY': '方向课程',
      'YQXF': 28.5,
      'WCXF': 12.5,
      'YQWCKZS': 2,
      'WCKZS': 1,
      'SFTG': '0',
      'childIndexes': [1, 0],
    },
  ],
  'roots': [2],
};

Map<String, dynamic> _major(int length) => {
  'schema': 'cuc-audit/1',
  'plan': '交互艺术本科方案',
  'year': '2023',
  'planType': '主修',
  'term': '2025 秋',
  'selectionTerm': '2025 秋',
  'needed': 143,
  'earned': null,
  'enrolled': 3.5,
  'remaining': null,
  'groups': [
    for (int i = 0; i < length; i++)
      {
        'KZM': '方向模块 $i',
        'KZH': i,
        'FKZH': i - 1,
        'WCXF': 0,
        'YQMS': 1,
        'WCMS': null,
        if (i == 0) 'WCKZS': 0,
        'SFTG': '7',
        'childIndexes': [if (i < length - 1) i + 1],
      },
  ],
  'roots': [0],
};

void main() {
  final courses = File('examples/courses.json').readAsBytesSync();
  final audit = File('examples/audit.json').readAsBytesSync();
  test('sample files keep Beijing dates, all missing states and eligibility separate', () {
    final book = CourseBook.parse(courses);
    final first = book.courses.first;
    expect(first.name, '声音设计基础');
    expect(first.id, '401');
    expect(first.resources!.last.downloadable, false);
    expect(first.homeworks!.first.due, DateTime.utc(2026, 11, 18, 23, 59));
    expect(first.attendance!.first.time, DateTime.utc(2026, 9, 23, 10));
    expect(first.attendance!.last.status, '缺勤');
    expect(book.courses.last.attendance, isNull);
    expect(book.courses.last.resources, isEmpty);
    final program = AuditSnapshot.parse(audit);
    expect(program.roots.length, 2);
    expect(program.nodes[5].rule!.description, contains('另一个方向'));
    expect(program.needed, 122.5);
    expect(program.remaining, 32.5);
    expect(() => CourseBook.parse(audit), throwsFormatException);
    expect(() => AuditSnapshot.parse(courses), throwsFormatException);
  });
  test('ambiguous and malformed files fail, restricted work stays masked', () {
    final src = jsonDecode(utf8.decode(courses));
    CourseBook decode() => CourseBook.parse(utf8.encode(jsonEncode(src)));
    final row = src['courses'][0];
    final closed = row['homeworks'][1];
    closed['description'] = '不应出现';
    closed['uploads'] = [
      {'name': '不应出现'},
    ];
    row['attendance'][0]['rollcall_status'] = 'in_progress';
    expect(decode().courses.first.homeworks!.last.files, isEmpty);
    expect(decode().courses.first.homeworks!.last.description, isEmpty);
    expect(decode().courses.first.attendance!.first.status, '待核对');
    src['courses'][1]['id'] = row['id'].toString();
    expect(decode, throwsFormatException);
    src['courses'][1]['id'] = 42;
    row['homeworks'][0]['deadline'] = '2026-02-31T02:00:00Z';
    expect(decode, throwsFormatException);
  });
  test(
    'arbitrary depth uses an iterative traversal and rejects malformed forests',
    () {
      final deep = AuditSnapshot.parse(_bytes(_major(5000)));
      expect(deep.nodes.length, 5000);
      expect(deep.roots, [0]);
      expect(deep.nodes.first.children, [1]);
      expect(deep.needed, 143);
      expect(deep.enrolled, 3.5);
      expect(deep.earned, isNull);
      expect(deep.remaining, isNull);
      for (final children in [
        [0],
        [1, 1],
        [-1],
        [2],
        [1, 0],
        ['1'],
      ]) {
        final bad = _major(2);
        bad['groups'][0]['childIndexes'] = children;
        expect(() => AuditSnapshot.parse(_bytes(bad)), throwsFormatException);
      }
      for (final roots in [
        [],
        [0, 0],
        [1],
        [6],
        [0, 1],
      ]) {
        final bad = _major(2)..['roots'] = roots;
        expect(() => AuditSnapshot.parse(_bytes(bad)), throwsFormatException);
      }
    },
  );

  test('minor curriculum keeps its rules and completed groups distinct', () {
    final audit = AuditSnapshot.parse(_bytes(_minor()));
    expect(audit.earned, 12.5);
    expect(audit.enrolled, 0);
    expect(audit.nodes[1].rule?.maximumCredits, 24.5);
    expect(audit.nodes[1].rule?.description, _rule);
    final explorer = GroupExplorer(audit)..toggle(2);
    expect(explorer.visible(), [(2, 0), (1, 1), (0, 1)]);
    explorer.incomplete = true;
    expect(explorer.visible(), [(2, 0), (1, 1)]);
    explorer.searchText = '不能匹配';
    expect(explorer.visible(), isEmpty);
    explorer.searchText = '声音模块';
    expect(explorer.visible(), [(1, 1)]);
  });

  test('deep searches do not recurse or confuse unknown results with incomplete groups', () {
    final explorer = GroupExplorer(AuditSnapshot.parse(_bytes(_major(5000))));
    explorer.incomplete = true;
    expect(explorer.visible(), isEmpty);
    explorer.incomplete = false;
    explorer.searchText = '方向模块 4999';
    expect(explorer.visible(), [(4999, 4999)]);
    explorer.searchText = '';
    expect(explorer.visible(), [(0, 0)]);
  });
}
