import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Only display preferences belong in this file. Account data stays in the
/// native per-profile store. Keep unknown fields on upgrades from v0.4.
final class AppPreferences extends ChangeNotifier {
  AppPreferences([this.file]);
  final File? file;
  bool dark = false, reduced = false, saveError = false;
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
  }

  Map<String, dynamic> _fields() => {
    ..._saved,
    'dark': dark,
    'reduced': reduced,
  };

  void setDark(bool b) {
    dark = b;
    _save();
  }

  void setReduced(bool b) {
    reduced = b;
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
