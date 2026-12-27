import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

Widget noticeLine(BuildContext c, String text, VoidCallback tap) => Tap(
  onTap: tap,
  fill: c.c.primaryContainer,
  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
  child: Row(
    children: [
      Icon(Icons.info_outline, color: c.c.primary, size: 19),
      gap,
      Expanded(
        child: Text(text, style: style(14, color: c.c.onPrimaryContainer)),
      ),
      const Icon(Icons.chevron_right, size: 19),
    ],
  ),
);
Widget emptyNote(BuildContext c, String text) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 16),
  child: Text(text, style: style(15, color: c.muted)),
);

class EmptyPane extends StatelessWidget {
  const EmptyPane(this.text, {super.key, this.onDetails});
  final String text;
  final VoidCallback? onDetails;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          emptyNote(context, text),
          if (onDetails != null)
            TextButton(onPressed: onDetails, child: const Text('查看同步状态')),
        ],
      ),
    ),
  );
}

Widget lineTabs(
  BuildContext context,
  List<String> items,
  int current,
  ValueChanged<int> pick, {
  bool smallTabs = false,
}) {
  final size = smallTabs || MediaQuery.sizeOf(context).width < 370
      ? 15.0
      : MediaQuery.sizeOf(context).width < 850
      ? 16.0
      : 19.0;
  final spacious = !smallTabs && MediaQuery.sizeOf(context).width >= 400;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (i, text) in items.indexed)
        Padding(
          padding: EdgeInsets.only(
            right: i == items.length - 1
                ? 0
                : smallTabs
                ? 14
                : 24,
          ),
          child: Semantics(
            selected: current == i,
            child: Tap(
              onTap: () => pick(i),
              radius: 3,
              child: Container(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: current == i
                          ? context.c.primary
                          : Colors.transparent,
                      width: 4,
                    ),
                  ),
                ),
                padding: EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: spacious ? 10 : 4,
                ),
                child: Text(
                  text,
                  style: style(
                    size,
                    color: i == current ? context.c.primary : context.muted,
                    weight: i == current ? bold : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

Widget actionLink(
  BuildContext c,
  String title,
  VoidCallback tap, {
  IconData? icon,
  bool arrow = true,
  Color? color,
  double size = 15,
}) {
  final ink = color ?? c.c.primary;
  return Tap(
    onTap: tap,
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, color: ink, size: size + 5), gap],
        Text(
          title,
          style: style(size, color: ink, weight: semi),
        ),
        if (arrow)
          Icon(Icons.chevron_right_rounded, size: size + 5, color: ink),
      ],
    ),
  );
}

Widget sectionHeading(String name, {Widget? action, double size = 21}) => Row(
  children: [
    Expanded(
      child: Text(name, style: style(size, weight: bold)),
    ),
    ?action,
  ],
);

Widget summaryTile(
  BuildContext context,
  Widget icon,
  String title,
  String subtitle,
  VoidCallback onTap, {
  String? badge,
}) => Tap(
  onTap: onTap,
  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
  child: Row(
    children: [
      icon,
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: style(16, weight: semi),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (subtitle.isNotEmpty) const SizedBox(height: 5),
            if (subtitle.isNotEmpty)
              Text(
                subtitle,
                style: style(13, color: context.muted),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
      gap,
      if (badge != null) small(badge, context, color: context.red),
      Icon(Icons.chevron_right_rounded, size: 18, color: context.muted),
    ],
  ),
);

void showDetails(
  BuildContext context,
  String label,
  String title,
  List<Widget> rows,
) {
  panel<void>(
    context,
    label,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: style(22, weight: bold)),
        const SizedBox(height: 14),
        ...rows,
      ],
    ),
  );
}
