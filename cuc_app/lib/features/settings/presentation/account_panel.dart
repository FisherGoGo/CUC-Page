import 'dart:io';

import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/sync/account_session.dart';
import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/features/settings/presentation/display_settings.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:material_ui/material_ui.dart';

class AccountPanel extends StatelessWidget {
  const AccountPanel(this.sync, {super.key});
  final AccountSession sync;

  String _stamp(CampusPart part, DateTime at) {
    final time = syncStamp(at);
    if (sync.recovered.contains(part)) return '上次有效缓存 · $time';
    if (sync.cached.contains(part)) return '本机缓存 · $time';
    final issue = sync.issues[part];
    if (issue != null && issue != SyncIssue.partial) return '上次成功 · $time';
    return time;
  }

  Widget _section(BuildContext context, CampusPart part) {
    final title = part == CampusPart.timetable && sync.weekCount > 1
        ? '${part.label} · ${sync.weekCount} 周'
        : part.label;
    final issue = sync.issueLabel(part);
    final at = sync.updated[part];
    final stamp = at != null ? _stamp(part, at) : '尚未同步';
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 3,
                  children: [
                    Text(title, style: style(14)),
                    Text(stamp, style: style(13, color: context.muted)),
                  ],
                ),
                if (issue != null)
                  Text(issue, style: style(13, color: context.red)),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: '单独同步${part.label}',
          onPressed: sync.busy ? null : () => sync.refreshPart(part),
          icon: const Icon(Icons.refresh_rounded, size: 20),
        ),
      ],
    );
  }

  Future<void> _exit(BuildContext context, {bool renew = false}) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(renew ? '重新认证？' : '退出本机登录？'),
        content: const Text('将清除登录状态、本机同步数据和任务处理标记。学校记录和其他设备不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(renew ? '清除并重新登录' : '退出并清除'),
          ),
        ],
      ),
    );
    if (confirm == true && context.mounted) {
      Navigator.pop(context);
      await sync.signOut();
      if (renew && !sync.clearFailed) {
        await sync.signIn(wechat: Platform.isWindows);
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: sync,
    builder: (context, _) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(sync.statusText, style: style(20, weight: bold)),
          ),
          if (sync.sessionNote case final note?) ...[
            gap,
            Text(note, style: style(13, color: context.muted)),
          ],
          if (sync.busy) ...[
            const SizedBox(height: 14),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (sync.needsLogin) ...[
            gap,
            Text(
              '可以先单独同步失效的系统。重新认证会清除本机旧数据，避免混入其他账号的记录。',
              style: style(13, color: context.muted),
            ),
            TextButton(
              onPressed: sync.busy ? null : () => _exit(context, renew: true),
              child: const Text('重新认证'),
            ),
          ],
          for (final site in CampusSite.values) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(site.label, style: style(16, weight: semi)),
                ),
                TextButton(
                  onPressed: sync.busy ? null : () => sync.refresh(only: site),
                  child: Text(
                    sync.issues.keys.any((part) => part.site == site)
                        ? '重试${site.label}'
                        : '同步${site.label}',
                  ),
                ),
              ],
            ),
            for (final part in CampusPart.values.where((p) => p.site == site))
              _section(context, part),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: sync.busy ? null : sync.refresh,
            icon: const Icon(Icons.sync_rounded),
            label: const Text('全部同步'),
          ),
          gap,
          Text(
            '可离线查看上次同步的内容。每项最多保留一份 7 天内的旧记录，用于恢复损坏的单项数据。退出登录会一并清除。',
            style: style(13, color: context.muted),
          ),
          const SizedBox(height: 16),
          const Divider(),
          gap,
          const DisplaySettings(),
          gap,
          TextButton(
            onPressed: () => _exit(context),
            child: Text('退出本机登录', style: style(14, color: context.red)),
          ),
        ],
      );
    },
  );
}
