import 'package:cuc_page/shared/theme/visual.dart';
import 'package:material_ui/material_ui.dart';

void notice(BuildContext context, String message, {VoidCallback? undo}) {
  final m = ScaffoldMessenger.of(context);
  m.clearSnackBars();
  m.showSnackBar(
    SnackBar(
      content: Text(message),
      margin: MediaQuery.sizeOf(context).width < 700
          ? const EdgeInsets.fromLTRB(14, 0, 14, 14)
          : null,
      persist: undo != null && MediaQuery.accessibleNavigationOf(context),
      duration: const Duration(seconds: 3),
      width: MediaQuery.sizeOf(context).width > 700 ? 360 : null,
      action: undo == null
          ? null
          : SnackBarAction(label: '撤销', onPressed: undo),
    ),
  );
}

Future<T?> panel<T>(
  BuildContext context,
  String title,
  Widget child, {
  bool scrollBody = true,
}) {
  final mobile = MediaQuery.sizeOf(context).width < 740;
  Widget body(BuildContext ctx) => Padding(
    padding: EdgeInsets.only(
      bottom: mobile ? MediaQuery.viewInsetsOf(ctx).bottom : 0,
    ),
    child: SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 510,
          maxHeight: MediaQuery.sizeOf(ctx).height * .91,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (mobile)
              Container(
                width: 34,
                height: 4,
                margin: const EdgeInsets.only(top: 10),
                decoration: BoxDecoration(
                  color: ctx.c.outline,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: style(15, color: ctx.muted, weight: semi),
                    ),
                  ),
                  Tool(
                    Icons.close_rounded,
                    '关闭',
                    () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
            const Divider(),
            Flexible(
              child: !scrollBody
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                      child: child,
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 30),
                      child: child,
                    ),
            ),
          ],
        ),
      ),
    ),
  );
  if (mobile) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.c.surface,
      builder: body,
    );
  }
  return showDialog<T>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: ctx.c.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 32),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: body(ctx),
    ),
  );
}

class Fact extends StatelessWidget {
  const Fact(this.icon, this.value, {super.key, this.color});
  final IconData icon;
  final String value;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Icon(icon, color: context.muted, size: 22),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            value,
            style: style(
              MediaQuery.sizeOf(context).width >= 1180 ? 17 : 15,
              color: color ?? context.c.onSurface,
            ),
          ),
        ),
      ],
    ),
  );
}
