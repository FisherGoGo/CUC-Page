import 'package:cuc_page/app/navigation/campus_navigation.dart';
import 'package:cuc_page/core/brand.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/desktop_frame.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:material_ui/material_ui.dart';

class CampusBar extends StatelessWidget {
  const CampusBar({
    super.key,
    required this.tab,
    required this.onTab,
    required this.onAccount,
  });
  final CampusSection tab;
  final ValueChanged<CampusSection> onTab;
  final VoidCallback onAccount;
  @override
  Widget build(BuildContext context) {
    final rail = context.wide;
    Widget item(CampusSection section) {
      final selected = section == tab;
      final color = selected ? context.c.primary : context.c.onSurface;
      final icon = Icon(section.icon, size: rail ? 32 : 30, color: color);
      final label = Text(
        section.label,
        style: style(
          rail ? 18 : 15,
          weight: selected ? bold : FontWeight.w500,
          color: color,
        ),
      );
      return Semantics(
        selected: selected,
        child: Tap(
          onTap: () => onTab(section),
          fill: rail && selected ? context.c.primaryContainer : null,
          radius: 12,
          child: SizedBox(
            height: rail
                ? 58
                : context.pageWidth >= 400
                ? 76
                : 70,
            child: rail
                ? Row(
                    children: [
                      SizedBox(width: context.pageWidth >= 1100 ? 23 : 12),
                      icon,
                      SizedBox(width: context.pageWidth >= 1100 ? 20 : 12),
                      Flexible(child: label),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      icon,
                      const SizedBox(height: 3),
                      Flexible(
                        child: FittedBox(fit: BoxFit.scaleDown, child: label),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    if (!rail) {
      return DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.line)),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              for (final section in CampusSection.values)
                Expanded(child: item(section)),
            ],
          ),
        ),
      );
    }
    final compact = context.pageWidth < 1100;
    return Container(
      width: compact ? 146 : context.pageWidth.clamp(1100, 1390) * .153,
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 14),
      decoration: BoxDecoration(
        color: context.c.surfaceContainerLow,
        border: Border(right: BorderSide(color: context.line)),
      ),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(
                top: MediaQuery.sizeOf(context).height < 550
                    ? 18
                    : windowsDesktop
                    ? 27
                    : 42,
              ),
              children: [
                windowDragArea(
                  IgnorePointer(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          children: [
                            const PlaneMark(size: 38),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  Brand.name,
                                  style: style(21, weight: bold, spacing: 1),
                                ),
                                Text(
                                  Brand.english,
                                  style: style(
                                    12,
                                    weight: semi,
                                    color: context.muted,
                                    spacing: .25,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: MediaQuery.sizeOf(context).height < 550 ? 14 : 46,
                ),
                for (final section in CampusSection.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: item(section),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Tap(
              tip: '账号与同步',
              onTap: onAccount,
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(Icons.account_circle_outlined, size: 28),
                  const SizedBox(width: 12),
                  Flexible(child: Text('设置', style: style(17))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
