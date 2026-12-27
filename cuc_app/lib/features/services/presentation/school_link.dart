import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/features/services/domain/labs.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

Future<void> openSchool(
  BuildContext context,
  CampusData data,
  SchoolService service, {
  Laboratory? lab,
}) async {
  if (data.preview) {
    notice(context, '当前为示例模式，登录后可打开学校页面');
    return;
  }
  try {
    await data.openService(service, lab: lab);
  } catch (_) {
    if (context.mounted) notice(context, '未能打开学校页面，请检查系统浏览器');
  }
}

class SchoolLink extends StatelessWidget {
  const SchoolLink(this.data, this.service, this.label, {super.key, this.lab});
  final CampusData data;
  final SchoolService service;
  final String label;
  final Laboratory? lab;
  @override
  Widget build(BuildContext context) => Tap(
    tip: '在系统浏览器中打开',
    onTap: () => openSchool(context, data, service, lab: lab),
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: style(14, weight: semi, color: context.c.primary),
        ),
        const SizedBox(width: 5),
        Icon(Icons.open_in_new_rounded, size: 17, color: context.c.primary),
      ],
    ),
  );
}
