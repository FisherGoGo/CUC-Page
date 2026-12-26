import 'dart:io';

import 'package:flutter/services.dart';

Future<void> loadPreviewFonts() async {
  final windows = Platform.environment['WINDIR'] ?? r'C:\Windows';
  final fonts = '$windows/Fonts';
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? r'D:\Tools\flutter';
  final bundled = '$sdk/bin/cache/artifacts/material_fonts';
  for (final family in {
    'Segoe UI': [
      '$fonts/segoeui.ttf',
      '$fonts/seguisb.ttf',
      '$fonts/segoeuib.ttf',
    ],
    'Microsoft YaHei UI': ['$fonts/msyh.ttc', '$fonts/msyhbd.ttc'],
    'Roboto': ['$bundled/roboto-regular.ttf', '$bundled/roboto-bold.ttf'],
    'MaterialIcons': ['$bundled/MaterialIcons-Regular.otf'],
  }.entries) {
    final loader = FontLoader(family.key);
    for (final path in family.value) {
      final bytes = File(path).readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}
