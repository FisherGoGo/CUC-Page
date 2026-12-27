import 'package:cuc_page/generated/campus_sites.g.dart';

export 'package:cuc_page/generated/campus_sites.g.dart';

enum LoginMode { silent, reconnect, school, wechat }

/// Native storage status only. No cookie, URL or identifier crosses this channel.
enum SessionResult { restored, saved, empty, unavailable }

enum CampusPart {
  timetable('学期课表', CampusSite.academic),
  exams('考试安排', CampusSite.academic),
  audit('学分进度', CampusSite.academic),
  tasks('畅课待办', CampusSite.lms),
  courses('本学期课程', CampusSite.lms);

  const CampusPart(this.label, this.site);
  final String label;
  final CampusSite site;
}

enum SyncIssue implements Exception {
  login('登录已过期，请重新认证'),
  permission('当前身份无权访问'),
  module('教务应用未能初始化'),
  student('未能确认唯一的本科学生身份'),
  cancelled('已取消登录'),
  timeout('等待超时，请重试'),
  wrongDay('学校返回了其他日期，请换一天重试'),
  stale('列表已变动，请重新查询'),
  network('暂时无法连接，请检查网络'),
  rateLimited('学校系统限制访问频率，请稍后再试'),
  unavailable('无法打开学校页面，请检查系统 WebView'),
  incomplete('返回数据不完整，请稍后重试'),
  partial('部分内容暂不可用'),
  recovered('已恢复上次有效缓存，等待刷新'),
  plan('需要在教务核对修读方案'),
  semester('未找到唯一的当前学期'),
  storage('无法保存本机缓存'),
  clear('本机清理未完成，请重试');

  const SyncIssue(this.label);
  final String label;
}
