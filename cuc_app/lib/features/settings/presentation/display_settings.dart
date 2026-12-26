import 'package:cuc_page/shared/theme/visual.dart';
import 'package:material_ui/material_ui.dart';

class DisplaySettings extends StatelessWidget {
  const DisplaySettings({super.key});
  @override
  Widget build(BuildContext context) {
    final prefs = context.preferences;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text('深色模式'),
          value: prefs.dark,
          onChanged: prefs.setDark,
        ),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text('减少动效'),
          value: prefs.reduced,
          onChanged: prefs.setReduced,
        ),
        if (prefs.saveError)
          Semantics(
            liveRegion: true,
            child: Text(
              '显示偏好暂时无法保存，重启后可能恢复原设置。',
              style: style(13, color: context.red),
            ),
          ),
      ],
    );
  }
}
