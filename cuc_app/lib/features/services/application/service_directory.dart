import 'package:cuc_page/core/sync/contracts.dart';

enum ServiceSection {
  spaces('教室与场地'),
  personal('个人查询');

  const ServiceSection(this.label);
  final String label;
}

/// The campus menu and global search share the same directory. A service can
/// start with a verified portal link, without adding a sync source or reader.
class ServiceEntry {
  const ServiceEntry(this.service, this.section, this.subtitle, this.keywords);
  final SchoolService service;
  final ServiceSection section;
  final String subtitle, keywords;
  String get title => service.label;
  bool get external => service.linkOnly;
}

const serviceDirectory = [
  ServiceEntry(
    SchoolService.rooms,
    ServiceSection.spaces,
    '按日期、时段和容量查可约教室',
    '空教室 自习室 找教室 教室借用 立德楼 博学楼 1教 48教',
  ),
  ServiceEntry(
    SchoolService.labs,
    ServiceSection.spaces,
    '查实验室地点和当天开放状态',
    '实验开放 机房 录音棚 实验室预约',
  ),
  ServiceEntry(
    SchoolService.venues,
    ServiceSection.spaces,
    '在学校系统查看演播馆等场馆',
    '演播室 场地 演播馆 转播车',
  ),
  ServiceEntry(
    SchoolService.card,
    ServiceSection.personal,
    '查看余额、账户状态和近期流水',
    '一卡通 饭卡 卡余额 交易记录 消费记录 账单',
  ),
  ServiceEntry(
    SchoolService.grades,
    ServiceSection.personal,
    '在本科教务查看正式成绩',
    '我的成绩 查分 绩点 成绩单 分数',
  ),
];
