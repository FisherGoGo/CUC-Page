// Standalone QA entrypoint. Render just the Flutter client area and never
// load the saved state from the interactive application.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cuc_page/app/campus_app.dart' as app;
import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final canvas = GlobalKey();
  final output = Platform.environment['CUC_CAPTURE_PNG'];
  if (output == null) exit(2);
  runApp(
    RepaintBoundary(
      key: canvas,
      child: app.CampusApp(model: AppPreferences()),
    ),
  );
  await binding.waitUntilFirstFrameRasterized;
  await Future<void>.delayed(const Duration(milliseconds: 1100));
  await binding.endOfFrame;
  final boundary =
      canvas.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(
    pixelRatio: View.of(canvas.currentContext!).devicePixelRatio,
  );
  final pixels = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (pixels == null) exit(3);
  await File(output).writeAsBytes(
    pixels.buffer.asUint8List(pixels.offsetInBytes, pixels.lengthInBytes),
    flush: true,
  );
  exit(0);
}
