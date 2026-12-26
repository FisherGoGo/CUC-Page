import 'package:cuc_page/app/account_gate.dart';
import 'package:cuc_page/app/sync/campus_sync.dart';
import 'package:cuc_page/core/brand.dart';
import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/desktop_frame.dart';
import 'package:material_ui/material_ui.dart';

class CampusApp extends StatelessWidget {
  const CampusApp({super.key, required this.model, this.sync}) : _demo = false;

  /// A standalone desktop preview never opens the installed account profile
  /// or loads the user's preference file, including on an already-used PC.
  CampusApp.demo({super.key})
    : model = AppPreferences(),
      sync = null,
      _demo = true;
  final bool _demo;
  final CampusSync? sync;
  final AppPreferences model;
  Widget get preview => _demo
      ? const Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Expanded(child: OfflinePreview()),
                Padding(
                  padding: EdgeInsets.all(6),
                  child: Text('离线演示 · 示例数据，关闭后重置'),
                ),
              ],
            ),
          ),
        )
      : const OfflinePreview();
  @override
  Widget build(BuildContext context) => Store(
    model: model,
    child: Builder(
      builder: (context) {
        final prefs = context.preferences;
        return MaterialApp(
          title: Brand.title,
          debugShowCheckedModeBanner: false,
          theme: design(false),
          darkTheme: design(true),
          themeMode: prefs.dark ? ThemeMode.dark : ThemeMode.light,
          themeAnimationDuration: prefs.reduced ? Duration.zero : ease,
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(
                disableAnimations: prefs.reduced || media.disableAnimations,
              ),
              child: windowsDesktop ? DesktopFrame(child: child!) : child!,
            );
          },
          home: sync == null ? preview : AccountGate(sync: sync!),
        );
      },
    ),
  );
}
