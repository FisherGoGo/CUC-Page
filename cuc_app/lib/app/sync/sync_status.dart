import 'package:cuc_page/app/sync/campus_repository.dart';
import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/features/schedule/data/semester.dart';

/// UI presentation of a run. Reader and cache failures never expose their raw
/// error objects to the screen.
final class SyncStatus {
  SyncStatus(this.data);
  final CampusRepository data;
  String? notice, phase;
  bool preparing = false,
      restoring = false,
      clearing = false,
      clearFailed = false;
  bool get busy => phase != null || restoring || clearing;
  Map<CampusPart, SyncIssue> get issues => data.issues;
  bool get needsAttention => issues.isNotEmpty || notice != null;
  bool get needsLogin => issues.values.contains(SyncIssue.login);

  String? sessionNote(SessionResult? status) {
    if (busy || needsLogin || !data.hasData) return null;
    return switch (status) {
      SessionResult.unavailable => '设备未能保存或恢复部分登录状态，重启后可能需要重新认证。',
      SessionResult.saved => '登录状态已在本机加密保存。学校会话到期后需重新认证。',
      SessionResult.empty => '本次没有可保存的临时会话，重启后将尝试使用学校原有登录状态。',
      _ => null,
    };
  }

  DateTime? get latest => data.updated.values.fold<DateTime?>(
    null,
    (a, b) => a == null || b.isAfter(a) ? b : a,
  );

  String? issueLabel(CampusPart part) {
    final issue = issues[part];
    if (issue == SyncIssue.partial &&
        part == CampusPart.courses &&
        data.book?.courses.any(
              (c) => c.attendanceCachedAt != null || c.gradingCachedAt != null,
            ) ==
            true) {
      return '部分课程信息未能更新，已标注上次记录';
    }
    if (issue == SyncIssue.partial &&
        part == CampusPart.exams &&
        data.exams?.pending?.firstOrNull?.cachedAt != null) {
      return '待排考试暂未更新，已保留上次记录';
    }
    if (part != CampusPart.timetable || issue != SyncIssue.partial) {
      return issue?.label;
    }
    return switch (data.semester?.coverage) {
      TermCoverage.invalid => '学期排课格式异常，暂时只能查看本周',
      TermCoverage.weekOnly => '学期课表未能下载，暂时只能查看本周',
      TermCoverage.retained => '本周课表已更新，其他周沿用上次的课表',
      _ => '学期课表已更新，部分调课信息未同步',
    };
  }

  String get statusText {
    if (clearing) return preparing ? '正在准备登录' : '正在退出本机登录';
    if (restoring) return '正在读取本机数据';
    if (phase != null) return phase!;
    if (notice != null) return notice!;
    if (needsLogin) return '部分登录已过期';
    if (issues.isNotEmpty) {
      if (issues.length == 1) return issueLabel(issues.keys.single)!;
      if (issues.values.toSet().length == 1) return issues.values.first.label;
      return '部分内容未更新';
    }
    final last = latest;
    if (last == null) return '尚未连接';
    if (data.cached.length == data.updated.length) {
      return '本机缓存 · ${syncStamp(last)}';
    }
    return '${syncStamp(last)} 同步';
  }
}
