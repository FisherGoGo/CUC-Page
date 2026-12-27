import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/features/services/application/service_directory.dart';
import 'package:cuc_page/features/services/application/services_controller.dart';
import 'package:cuc_page/features/services/presentation/card_view.dart';
import 'package:cuc_page/features/services/presentation/lab_finder.dart';
import 'package:cuc_page/features/services/presentation/room_finder.dart';
import 'package:cuc_page/features/services/presentation/school_link.dart';
import 'package:cuc_page/features/services/presentation/service_icon.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:cuc_page/shared/widgets/pane_list.dart';
import 'package:material_ui/material_ui.dart';

class ServicesPage extends StatelessWidget {
  const ServicesPage({super.key, required this.data, required this.controller});
  final CampusData data;
  final ServicesController controller;
  @override
  Widget build(BuildContext context) {
    final selected = controller.selected;
    final active = selected ?? (context.wide ? SchoolService.rooms : null);
    Widget link(ServiceEntry entry) {
      final service = entry.service;
      final current = active == service;
      final ink = current ? context.c.primary : context.c.onSurface;
      return Semantics(
        selected: current,
        child: Tap(
          onTap: () => entry.external
              ? openSchool(context, data, service)
              : controller.select(service),
          fill: current ? context.c.primaryContainer : null,
          radius: 10,
          padding: EdgeInsets.symmetric(
            vertical: 16,
            horizontal: context.wide ? 12 : 2,
          ),
          child: Row(
            children: [
              Icon(
                serviceIcon(service),
                color: current ? ink : context.colorOf(service.index),
                size: 26,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      style: style(17, weight: semi, color: ink),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.subtitle,
                      style: style(13, color: context.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                entry.external
                    ? Icons.open_in_new_rounded
                    : Icons.chevron_right_rounded,
                size: entry.external ? 18 : 22,
                color: context.muted,
              ),
            ],
          ),
        ),
      );
    }

    final directory = PaneList(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        for (final section in ServiceSection.values) ...[
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 7),
            child: Text(
              section.label,
              style: style(14, color: context.muted, weight: semi),
            ),
          ),
          for (final e in serviceDirectory.where(
            (entry) => entry.section == section,
          )) ...[link(e), const Divider()],
        ],
      ],
    );
    final detail = switch (active) {
      SchoolService.rooms => RoomFinder(
        data,
        key: ValueKey(selected),
        automatic: selected != null,
        selection: controller.rooms,
      ),
      SchoolService.labs => LabFinder(data),
      SchoolService.card => CampusCardView(data),
      SchoolService.grades || SchoolService.venues || null => null,
    };
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: context.inset),
      child: !context.wide || active == null || detail == null
          ? detail ?? directory
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 40, child: directory),
                const SizedBox(width: 22),
                const VerticalDivider(width: 1),
                const SizedBox(width: 24),
                Expanded(
                  flex: 60,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 16, bottom: 10),
                        child: sectionHeading(active.label, size: 23),
                      ),
                      Expanded(child: detail),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
