import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/features/academic/domain/audit_snapshot.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/layout.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

Widget creditBar(BuildContext context, double ratio, double h) => ClipRRect(
  borderRadius: BorderRadius.circular(h),
  child: LinearProgressIndicator(
    color: context.c.onSurface,
    backgroundColor: context.line,
    value: ratio.clamp(0, 1),
    borderRadius: BorderRadius.circular(h),
    minHeight: h,
    stopIndicatorRadius: 0,
    trackGap: 0,
  ),
);

class AcademicOverview extends StatelessWidget {
  const AcademicOverview(this.data, {super.key});
  final AuditSnapshot data;
  void plan(BuildContext context) => showDetails(context, '方案详情', data.plan, [
    Fact(
      Icons.school_outlined,
      joined([data.year, data.planType].whereType<String>()),
    ),
    if (data.term != null) Fact(Icons.calendar_month, '在修学期  ${data.term}'),
    if (data.selectionTerm != null)
      Fact(Icons.event_note, '课程组学期  ${data.selectionTerm}'),
    const Fact(Icons.info_outline, '学分和达标状态来自教务系统的学业完成查询。在修学分单列。'),
    if (data.differs)
      const Fact(Icons.compare_arrows, '个人方案记录与学业完成查询的已获学分不同，此处采用学业完成查询值。'),
    if (data.hasWarnings) const Fact(Icons.error_outline, '部分要求或数值需在学校系统中核对。'),
  ]);
  @override
  Widget build(BuildContext context) {
    final wide = context.wide;
    final ratio = data.needed != null && data.needed! > 0 && data.earned != null
        ? data.earned! / data.needed!
        : null;
    final sub = wide ? 19.0 : 14.0;
    Widget metric(
      String title,
      String value, {
      bool missing = false,
      String? rest,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: style(sub, color: context.muted)),
        gap,
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              text: value,
              style: style(
                48,
                weight: bold,
                color: missing ? context.c.primary : null,
              ),
              children: [
                if (rest != null)
                  TextSpan(
                    text: ' / $rest',
                    style: style(26, color: context.muted),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: wide ? 24 : 12),
        Tap(
          onTap: () => plan(context),
          tip: '查看方案详情',
          child: Row(
            children: [
              Expanded(
                child: Text(
                  data.plan,
                  style: style(wide ? 27 : 18, weight: bold),
                ),
              ),
              if (wide)
                Text(
                  '方案详情',
                  style: style(16, color: context.c.primary, weight: semi),
                ),
              Icon(
                Icons.chevron_right,
                color: wide ? context.c.primary : context.muted,
              ),
            ],
          ),
        ),
        SizedBox(height: wide ? 28 : 12),
        if (wide)
          Row(
            children: [
              Expanded(
                child: metric('尚缺学分', credits(data.remaining), missing: true),
              ),
              SizedBox(
                height: 76,
                child: VerticalDivider(width: 50, color: context.line),
              ),
              Expanded(
                child: metric(
                  '已获 / 要求',
                  credits(data.earned),
                  rest: credits(data.needed),
                ),
              ),
              SizedBox(
                height: 76,
                child: VerticalDivider(width: 50, color: context.line),
              ),
              Expanded(child: metric('在修学分', credits(data.enrolled))),
            ],
          )
        else ...[
          Text.rich(
            TextSpan(
              text: '尚缺 ',
              style: style(21, weight: bold),
              children: [
                TextSpan(
                  text: credits(data.remaining),
                  style: style(43, color: context.c.primary, weight: bold),
                ),
                const TextSpan(text: ' 学分'),
              ],
            ),
          ),
          gap,
          Wrap(
            spacing: 26,
            children: [
              Text(
                '已获 ${credits(data.earned)} / ${credits(data.needed)}',
                style: style(16, weight: semi),
              ),
              Text(
                '在修 ${credits(data.enrolled)}',
                style: style(16, weight: semi),
              ),
            ],
          ),
        ],
        SizedBox(height: wide ? 24 : 13),
        if (ratio != null)
          Row(
            children: [
              Expanded(child: creditBar(context, ratio, wide ? 13 : 10)),
              gap,
              Text(
                '${(ratio * 100).toStringAsFixed(1)}%',
                style: style(wide ? 20 : 15, weight: bold),
              ),
            ],
          ),
        gap,
        Text('在修学分未计入已获学分', style: style(wide ? 15 : 13, color: context.muted)),
        Divider(height: wide ? 56 : 30),
      ],
    );
  }
}
