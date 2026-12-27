import 'package:cuc_page/app/navigation/campus_navigation.dart';
import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/time/calendar.dart' hide origin;
import 'package:cuc_page/features/schedule/presentation/week_picker.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/desktop_frame.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:material_ui/material_ui.dart';

class CampusHeader extends StatelessWidget {
  const CampusHeader({
    super.key,
    required this.route,
    required this.sync,
    required this.onSearch,
    required this.syncStatus,
    required this.onAccount,
    this.onBack,
  });
  final CampusRoute route;
  final CampusData sync;
  final String syncStatus;
  final VoidCallback onSearch, onAccount;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final tab = route.section;
    final calendar = route.calendar;
    final showing = calendar?.activeDay(sync) ?? sync.today;
    final term = semesterName(
      sync.audit?.term ?? sync.catalog.firstOrNull?.term ?? '',
    );
    final week = sync.weekAt(showing);
    final when = date(showing);
    final title = switch (tab) {
      CampusSection.today => dayName(showing),
      CampusSection.tasks => '作业与测验',
      CampusSection.services =>
        !context.wide && route is ServicesRoute
            ? (route as ServicesRoute).controller.selected?.label ?? '校园服务'
            : '校园服务',
      CampusSection.schedule when context.wide && calendar != null =>
        '${when.month}月',
      _ => tab.label,
    };
    final sub = switch (tab) {
      CampusSection.today => joined([
        if (context.wide) '周${weekName(showing)}',
        if (week != null) '第${week.week}周',
      ]),
      CampusSection.schedule =>
        context.wide && calendar != null ? '${when.year}年' : '',
      CampusSection.services => '',
      _ => context.wide ? term : '',
    };
    final framed = windowsDesktop && context.wide;
    final vertical = framed
        ? 16.0
        : context.wide
        ? 28.0
        : 10.0;
    return windowDragArea(
      ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: framed ? DesktopFrame.headerHeight : 0,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            context.inset,
            vertical,
            framed
                ? DesktopFrame.controlsInset
                : context.wide
                ? context.inset
                : 6,
            vertical,
          ),
          child: Row(
            children: [
              if (onBack != null)
                Tool(
                  Icons.arrow_back_rounded,
                  '返回上一级',
                  onBack,
                  box: 40,
                  size: 23,
                ),
              Flexible(
                fit: FlexFit.tight,
                child: Row(
                  children: [
                    Flexible(
                      flex: 2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Tap(
                          onTap:
                              tab == CampusSection.today &&
                                  week != null &&
                                  calendar != null
                              ? () => chooseWeek(context, sync, calendar)
                              : null,
                          tip: tab == CampusSection.today && week != null
                              ? '切换教学周'
                              : null,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title,
                                style: style(
                                  context.wide ? 35 : 26,
                                  weight: bold,
                                  spacing: -.7,
                                ),
                              ),
                              if (!context.wide &&
                                  tab == CampusSection.today &&
                                  week != null)
                                const Icon(Icons.keyboard_arrow_down, size: 22),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (sub.isNotEmpty) ...[
                      SizedBox(
                        width: context.pageWidth >= 1150
                            ? 30
                            : context.wide
                            ? 18
                            : 8,
                      ),
                      Flexible(
                        child: small(
                          sub,
                          context,
                          size: context.wide ? 18 : 15,
                        ),
                      ),
                    ],
                    if (route case ScheduleRoute(:final controller)
                        when context.wide) ...[
                      const SizedBox(width: 28),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: ScheduleTabs(controller),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (sync.busy)
                Tooltip(
                  message: syncStatus,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: syncStatus,
                      ),
                    ),
                  ),
                ),
              if (context.wide)
                Tap(
                  tip: '搜索',
                  onTap: onSearch,
                  fill: context.c.surfaceContainerHigh,
                  radius: 11,
                  child: SizedBox(
                    width: framed
                        ? (context.pageWidth >= 1100 ? 216 : 128)
                        : context.pageWidth >= 1100
                        ? 266
                        : 160,
                    height: framed ? 42 : 50,
                    child: Row(
                      children: [
                        const SizedBox(width: 15),
                        Icon(Icons.search, size: 22, color: context.muted),
                        gap,
                        Flexible(child: small('搜索', context, size: 16)),
                        const Spacer(),
                        if (context.pageWidth >= 1100)
                          small('Ctrl K', context, size: framed ? 13 : 15),
                        const SizedBox(width: 16),
                      ],
                    ),
                  ),
                )
              else ...[
                Tool(
                  Icons.search,
                  '搜索',
                  onSearch,
                  box: 44,
                  size: 28,
                  color: context.c.onSurface,
                ),
                Tool(
                  Icons.person_outline_rounded,
                  '账号与同步',
                  onAccount,
                  box: 44,
                  size: 31,
                  color: context.c.onSurface,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
