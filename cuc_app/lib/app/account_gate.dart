import 'dart:async';

import 'package:cuc_page/app/navigation/campus_shell.dart';
import 'package:cuc_page/app/preview_data.dart';
import 'package:cuc_page/app/sync/campus_sync.dart';
import 'package:cuc_page/features/settings/presentation/account_panel.dart';
import 'package:cuc_page/features/settings/presentation/display_settings.dart';
import 'package:cuc_page/features/settings/presentation/welcome_page.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/desktop_frame.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

class AccountGate extends StatefulWidget {
  const AccountGate({super.key, required this.sync});
  final CampusSync sync;
  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> with WidgetsBindingObserver {
  CampusSync get sync => widget.sync;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(sync.restore());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(sync.refreshDue());
  }

  void _demo() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (ctx) => Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                if (windowsDesktop) const Expanded(child: OfflinePreview()),
                ColoredBox(
                  color: ctx.c.primaryContainer,
                  child: Row(
                    children: [
                      TextButton.icon(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: const Text('返回登录'),
                      ),
                      const Spacer(),
                      Text('离线演示', style: style(13, color: ctx.c.primary)),
                      const SizedBox(width: 16),
                    ],
                  ),
                ),
                if (!windowsDesktop) const Expanded(child: OfflinePreview()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: sync,
    builder: (context, _) => sync.hasData
        ? CampusShell(
            sync: sync,
            onAccount: () => panel(context, '账号与同步', AccountPanel(sync)),
          )
        : WelcomePage(sync, _demo),
  );
}

class OfflinePreview extends StatefulWidget {
  const OfflinePreview({super.key});
  @override
  State<OfflinePreview> createState() => _OfflinePreviewState();
}

class _OfflinePreviewState extends State<OfflinePreview> {
  final demo = previewSession();
  @override
  void dispose() {
    demo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: demo,
    builder: (ctx, _) => CampusShell(
      sync: demo,
      onAccount: () {
        panel<void>(
          context,
          '演示设置',
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DisplaySettings(),
              Text('示例数据固定于第 11 周周三 09:52，离开后重置本次演示中的勾选。'),
            ],
          ),
        );
      },
    ),
  );
}
