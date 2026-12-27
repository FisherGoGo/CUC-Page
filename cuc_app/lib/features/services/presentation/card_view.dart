import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/core/time/calendar.dart';
import 'package:cuc_page/features/services/domain/campus_card.dart';
import 'package:cuc_page/features/services/presentation/school_link.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/lookup.dart';
import 'package:material_ui/material_ui.dart';

class CampusCardView extends StatefulWidget {
  const CampusCardView(this.data, {super.key});
  final CampusData data;
  @override
  State<CampusCardView> createState() => _CampusCardViewState();
}

class _CampusCardViewState extends State<CampusCardView>
    with WidgetsBindingObserver {
  bool visible = false, details = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && (visible || details)) {
      setState(() {
        visible = false;
        details = false;
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    // Keep the masked balance mounted even when the ledger scrolls offscreen.
    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: 10, bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CampusLookup<CardBalance>(
            data: data,
            read: data.balance,
            label: '正在查询校园卡余额',
            builder: (card, refresh) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('卡余额', style: style(16, weight: semi)),
                    ),
                    if (card.status.isNotEmpty)
                      Text(
                        '账户${card.status}',
                        style: style(14, color: context.muted),
                      ),
                    Tool(Icons.refresh_rounded, '刷新余额', () {
                      setState(() => visible = false);
                      refresh();
                    }),
                  ],
                ),
                Row(
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          visible ? yuan(card.cents) : '¥ ••••',
                          style: style(
                            36,
                            weight: bold,
                            color: context.c.primary,
                          ),
                        ),
                      ),
                    ),
                    gap,
                    Tool(
                      visible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      visible ? '隐藏余额' : '显示余额',
                      () => setState(() => visible = !visible),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
            ),
          ),
          Text(
            data.preview ? '这里展示的是示例金额和流水。' : '离开应用时自动隐藏。传页不保存余额和交易记录。',
            style: style(13, color: context.muted),
          ),
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 10),
          sectionHeading(
            '近期流水',
            size: 18,
            action: SchoolLink(data, SchoolService.card, '校园卡大厅'),
          ),
          if (!details)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton.icon(
                onPressed: () => setState(() => details = true),
                icon: const Icon(Icons.receipt_long_outlined, size: 20),
                label: const Text('查询近期流水'),
              ),
            )
          else
            _CardLedger(data, onHide: () => setState(() => details = false)),
        ],
      ),
    );
  }
}

/// Its lifetime is the expanded section, including a new, masked instance
/// after a background transition. No query or totals are stored in settings.
class _CardLedger extends StatefulWidget {
  const _CardLedger(this.data, {required this.onHide});
  final CampusData data;
  final VoidCallback onHide;

  @override
  State<_CardLedger> createState() => _CardLedgerState();
}

class _CardLedgerState extends State<_CardLedger> {
  CardPeriod period = CardPeriod.week;
  bool complete = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 8),
      Choose([for (final p in CardPeriod.values) p.label], period.index, (i) {
        if (i == period.index) return;
        setState(() {
          period = CardPeriod.values[i];
          complete = false;
        });
      }, stretched: true),
      Align(
        alignment: Alignment.centerRight,
        child: actionLink(
          context,
          '收起流水',
          widget.onHide,
          icon: Icons.visibility_off_outlined,
          arrow: false,
        ),
      ),
      CampusLookup<CardTransactions>(
        key: ValueKey((period, complete)),
        data: widget.data,
        read: () =>
            widget.data.transactions(period: period, complete: complete),
        label: complete ? '正在核对全部流水' : '正在查询流水',
        builder: (page, refresh) {
          final dateLabel = page.start == page.end
              ? compactDay(page.start)
              : '${compactDay(page.start)} – ${compactDay(page.end)}';
          final count = page.total == page.items.length
              ? '共 ${page.total} 笔'
              : '已显示 ${page.items.length} / ${page.total} 笔';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$dateLabel  ·  $count',
                      style: style(14, color: context.muted),
                    ),
                  ),
                  Tool(Icons.refresh_rounded, '刷新流水', refresh),
                ],
              ),
              if (page.totals case final totals?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Wrap(
                    spacing: 24,
                    runSpacing: 6,
                    children: [
                      Text(
                        '支出  ${yuan(totals.outgoing)}',
                        style: style(17, weight: semi),
                      ),
                      Text(
                        '入账  ${yuan(totals.incoming)}',
                        style: style(
                          17,
                          weight: semi,
                          color: context.colorOf(2),
                        ),
                      ),
                    ],
                  ),
                )
              else if (page.canExpand && !complete)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: OutlinedButton(
                    onPressed: () => setState(() => complete = true),
                    child: const Text('查询完整流水与合计'),
                  ),
                )
              else if (page.items.isNotEmpty)
                emptyNote(context, '仅显示第一页，请到校园卡大厅查看全部记录。'),
              const Divider(),
              if (page.items.isEmpty) emptyNote(context, '这段时间没有交易记录。'),
              for (final item in page.items) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.merchant, style: style(16, weight: semi)),
                            const SizedBox(height: 5),
                            Text(
                              joined([
                                '${compactDay(dayIndex(item.at))}  ${clock(item.at)}',
                                item.event,
                              ]),
                              style: style(13, color: context.muted),
                            ),
                          ],
                        ),
                      ),
                      gap,
                      Expanded(
                        flex: 2,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            '${item.cents > 0 ? '+' : ''}${yuan(item.cents)}',
                            style: style(
                              17,
                              weight: semi,
                              color: item.cents > 0 ? context.colorOf(2) : null,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),
              ],
            ],
          );
        },
      ),
    ],
  );
}
