import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Only display preferences belong in this file. Account data stays in the
/// native per-profile store. Keep unknown fields on upgrades from v0.4.
final class AppPreferences extends ChangeNotifier {
  AppPreferences([this.file]);
  final File? file;
  bool dark = false, reduced = false, weekView = false, saveError = false;
  bool showWeekend = false, incompleteOnly = false, homeProcessed = false;
  bool studyProgress = false;
  TaskListSettings tasks = const TaskListSettings();
  Map<String, dynamic> _saved = {};
  bool _disposed = false;
  Future<void> _writing = Future.value();
  Future<void> get flushed => _writing;
  static Future<AppPreferences> load() async {
    try {
      String? dir;
      if (Platform.isWindows) {
        final root = Platform.environment['LOCALAPPDATA'];
        if (root != null) dir = '$root/CUC-Helper-Flutter';
      } else if (Platform.isAndroid) {
        dir = await const MethodChannel('cn.cuchelper/paths')
            .invokeMethod<String>('filesDir');
      }
      if (dir == null) return AppPreferences()..saveError = true;
      final data = AppPreferences(File('$dir/preview-v2.json'));
      await data.restore();
      return data;
    } catch (_) {
      return AppPreferences()..saveError = true;
    }
  }

  Future<void> restore() async {
    if (file == null || !await file!.exists()) return;

    final fields = jsonDecode(await file!.readAsString());
    if (fields is! Map<String, dynamic>) throw const FormatException('偏好格式无效');
    _saved = fields;

    dark = fields['dark'] == true;
    reduced = fields['reduced'] == true;
    weekView = fields['weekView'] == true;
    showWeekend = fields['showWeekend'] == true;
    incompleteOnly = fields['incompleteOnly'] == true;
    homeProcessed = fields['homeProcessed'] == true;
    studyProgress = fields['studyProgress'] == true;
    tasks = TaskListSettings.fromJson(fields['taskList']);
  }

  Map<String, dynamic> _fields() => {
    ..._saved,
    'dark': dark,
    'reduced': reduced,
    'weekView': weekView,
    'showWeekend': showWeekend,
    'incompleteOnly': incompleteOnly,
    'homeProcessed': homeProcessed,
    'studyProgress': studyProgress,
    'taskList': tasks.toJson(),
  };

  void setDark(bool b) {
    dark = b;
    _save();
  }

  void setReduced(bool b) {
    reduced = b;
    _save();
  }

  void setWeekView(bool value) {
    if (weekView == value) return;
    weekView = value;
    _save();
  }

  void setTasks(TaskListSettings value) {
    tasks = value;
    _save();
  }

  void setShowWeekend(bool value) {
    if (showWeekend == value) return;
    showWeekend = value;
    _save();
  }

  void setIncompleteOnly(bool value) {
    if (incompleteOnly == value) return;
    incompleteOnly = value;
    _save();
  }

  void setHomeProcessed(bool value) {
    if (homeProcessed == value) return;
    homeProcessed = value;
    _save();
  }

  void setStudyProgress(bool value) {
    if (studyProgress == value) return;
    studyProgress = value;
    _save();
  }

  void _save() {
    notifyListeners();
    if (file == null) return;
    final snapshot = jsonEncode(_fields());
    _writing = _writing.then((_) async {
      final failedBefore = saveError;
      try {
        await file!.parent.create(recursive: true);
        final temp = File('${file!.path}.tmp');
        await temp.writeAsString(snapshot, flush: true);
        await temp.rename(file!.path);
        saveError = false;
      } catch (_) {
        saveError = true;
      }
      if (!_disposed && saveError != failedBefore) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Store only display options. Do not persist a selected course, task or query
/// in the device preferences, which may outlive an account.
class TaskListSettings {
  const TaskListSettings({
    this.status = 'pending',
    this.type = 'all',
    this.completion = 'all',
    this.reverseDue = false,
  });
  final String status, type, completion;
  final bool reverseDue;

  factory TaskListSettings.fromJson(Object? value) {
    if (value is! Map) return const TaskListSettings();
    String option(String key, String fallback) =>
        value[key] is String ? value[key] : fallback;
    return TaskListSettings(
      status: option('status', 'pending'),
      type: option('type', 'all'),
      completion: option('completion', 'all'),
      reverseDue: value['reverseDue'] == true,
    );
  }

  Map<String, Object> toJson() => {
    'status': status,
    'type': type,
    'completion': completion,
    'reverseDue': reverseDue,
  };
}
