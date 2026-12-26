import 'package:cuc_page/app/campus_app.dart';
import 'package:cuc_page/app/sync/campus_sync.dart';
import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (arguments.contains('--demo')) {
    runApp(CampusApp.demo());
    return;
  }
  runApp(CampusApp(model: await AppPreferences.load(), sync: CampusSync()));
}
