import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/tasks/domain/assignment.dart';
import 'package:flutter/foundation.dart';

enum TaskStatus {
  pending('待办'),
  open('未关闭'),
  closed('已关闭'),
  all('全部');

  const TaskStatus(this.label);
  final String label;
}

enum TaskType {
  all('全部'),
  homework('作业'),
  quiz('测验');

  const TaskType(this.label);
  final String label;
}

enum Completion {
  all('全部'),
  pending('未处理'),
  handled('已处理');

  const Completion(this.label);
  final String label;
}

@immutable
class TaskFilter {
  const TaskFilter({
    this.type = TaskType.all,
    this.completion = Completion.all,
    this.reverseDue = false,
  });
  final TaskType type;
  final Completion completion;
  final bool reverseDue;
  bool get active =>
      type != TaskType.all || completion != Completion.all || reverseDue;
  bool accepts(Assignment item, Set<String> handled) =>
      (type == TaskType.all || item.quiz == (type == TaskType.quiz)) &&
      (completion == Completion.all ||
          handled.contains(item.key) == (completion == Completion.handled));
  String get label => [
    if (type != TaskType.all) type.label,
    if (completion != Completion.all) completion.label,
    if (reverseDue) '从晚到早',
  ].join(' · ');
}

/// Server status, local completion and course are independent dimensions.
/// Closing the detail pane does not change any filters.
final class TaskController extends ChangeNotifier {
  TaskController({
    this._courseId,
    this._dueDay,
    Assignment? task,
    required DateTime now,
    AppPreferences? preferences,
  }) : _selectedKey = task?.key,
       _preferences = _courseId == null && task == null && _dueDay == null
           ? preferences
           : null,
       _status = _dueDay != null
           ? TaskStatus.all
           : task != null && !task.open(now)
           ? TaskStatus.closed
           : TaskStatus.open {
    final saved = _preferences?.tasks;
    if (saved == null) return;
    _status = TaskStatus.values.asNameMap()[saved.status] ?? TaskStatus.pending;
    _filter = TaskFilter(
      type: TaskType.values.asNameMap()[saved.type] ?? TaskType.all,
      completion:
          Completion.values.asNameMap()[saved.completion] ?? Completion.all,
      reverseDue: saved.reverseDue,
    );
  }

  final AppPreferences? _preferences;
  bool get remembersFilters => _preferences != null;
  void _saveView() => _preferences?.setTasks(
    TaskListSettings(
      status: _status.name,
      type: _filter.type.name,
      completion: _filter.completion.name,
      reverseDue: _filter.reverseDue,
    ),
  );
  TaskStatus _status;
  TaskFilter _filter = const TaskFilter();
  String? _courseId, _selectedKey;
  int? _dueDay;
  int? get dueDay => _dueDay;
  bool _hidden = false;
  TaskStatus get status => _status;
  TaskFilter get filter => _filter;
  String? get courseId => _courseId;
  bool get filtered => _courseId != null || _dueDay != null || _filter.active;
  bool get pickedTask => _selectedKey != null;

  void setCourse(String? id) {
    _courseId = id;
    _refresh();
  }

  void setStatus(TaskStatus status) {
    _status = status;
    _saveView();
    _refresh();
  }

  void apply(TaskFilter filter) {
    _filter = filter;
    _saveView();
    _refresh();
  }

  void clearFilters() {
    _courseId = null;
    _dueDay = null;
    _filter = const TaskFilter();
    _saveView();
    _refresh();
  }

  void _refresh() {
    _selectedKey = null;
    _hidden = false;
    notifyListeners();
  }

  void select(Assignment item) {
    _selectedKey = item.key;
    _hidden = false;
    notifyListeners();
  }

  void closeDetail() {
    _selectedKey = null;
    _hidden = true;
    notifyListeners();
  }

  Assignment? selected(List<Assignment> rows) => _hidden
      ? null
      : rows.where((item) => item.key == _selectedKey).firstOrNull ??
            rows.firstOrNull;

  /// Inputs are already ordered by the assignment repository. Undated rows
  /// stay last even when the user asks for the latest deadlines first.
  List<Assignment> visible(
    List<Assignment> work,
    Set<String> handled,
    DateTime now,
  ) {
    final rows = work
        .where(
          (w) =>
              (switch (_status) {
                TaskStatus.pending => w.pending,
                TaskStatus.open => w.open(now),
                TaskStatus.closed => !w.open(now),
                TaskStatus.all => true,
              }) &&
              (_courseId == null || w.courseId == _courseId) &&
              (_dueDay == null || w.day == _dueDay) &&
              _filter.accepts(w, handled),
        )
        .toList();
    if (!_filter.reverseDue) return rows;
    return [
      ...rows.reversed.where((w) => w.due != null),
      ...rows.where((w) => w.due == null),
    ];
  }
}

Map<String, List<Assignment>> groupByDeadline(
  Iterable<Assignment> rows,
  int today,
) {
  String section(Assignment w) {
    final d = w.day;
    if (d == null) return '未设截止时间';
    if (d == today) return '今天';
    if (d == today + 1) return '明天';
    if (d < today) return '已过截止时间';
    return d < monday(today) + 7 ? '本周' : '更晚';
  }

  final groups = <String, List<Assignment>>{};
  for (final row in rows) {
    groups.putIfAbsent(section(row), () => []).add(row);
  }
  return groups;
}
