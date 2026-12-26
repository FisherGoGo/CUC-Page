import 'dart:io';
import 'dart:math' as math;

import 'package:cuc_page/core/brand.dart';
import 'package:cuc_page/core/sync/account_session.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/desktop_frame.dart';
import 'package:material_ui/material_ui.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage(this.sync, this.demo, {super.key});
  final AccountSession sync;
  final VoidCallback demo;

  Widget _art(BuildContext context, double size) =>
      TweenAnimationBuilder<double>(
        duration: context.still
            ? Duration.zero
            : const Duration(milliseconds: 1100),
        curve: Curves.easeOutQuart,
        tween: Tween(begin: 0, end: 1),
        builder: (_, t, child) => CustomPaint(
          painter: _Orbit(t, context.c.primary, context.line),
          child: child,
        ),
        child: SizedBox.square(
          dimension: size,
          child: Center(child: PlaneMark(size: size * .24)),
        ),
      );

  Widget _content(BuildContext context, bool wide) {
    final desktop = Platform.isWindows;
    final busy = sync.busy;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            Brand.title,
            style: style(wide ? 40 : 35, weight: bold, spacing: -1.0),
          ),
        ),
        const SizedBox(height: 8),
        Text('同步学期课表、考试、课程任务与学业进度。', style: style(15, color: context.muted)),
        const SizedBox(height: 34),
        if (busy) ...[
          Text(sync.statusText, style: style(15, weight: semi)),
          const SizedBox(height: 16),
          const LinearProgressIndicator(minHeight: 3),
          const SizedBox(height: 10),
          if (!sync.clearing && !sync.restoring)
            TextButton(onPressed: sync.signOut, child: const Text('取消并退出本机登录')),
        ] else ...[
          if (sync.needsAttention)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                sync.statusText,
                style: style(14, color: context.red),
              ),
            ),
          if (sync.clearFailed)
            FilledButton(onPressed: sync.signOut, child: const Text('重新清理本机数据'))
          else ...[
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 51)),
              onPressed: () => sync.signIn(wechat: desktop),
              icon: Icon(
                desktop ? Icons.qr_code_rounded : Icons.school_outlined,
                size: 21,
              ),
              label: Text(
                desktop ? '微信扫码登录' : '学校统一身份认证',
                style: style(16, weight: semi),
              ),
            ),
            if (desktop) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 49)),
                icon: const Icon(Icons.school_outlined, size: 20),
                onPressed: () => sync.signIn(wechat: false),
                label: const Text('学校统一身份认证'),
              ),
            ],
          ],
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.lock_outline_rounded,
                  size: 15,
                  color: context.muted,
                ),
              ),
              gap,
              Expanded(
                child: Text(
                  '在学校页面完成认证。登录状态和校园数据加密保存在本机，可随时退出并清除。',
                  style: style(13, color: context.muted, height: 1.55),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Center(
            child: TextButton(onPressed: demo, child: const Text('浏览离线演示')),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: windowDragArea(
      SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 850;
            return SingleChildScrollView(
              hitTestBehavior: windowsDesktop
                  ? HitTestBehavior.deferToChild
                  : HitTestBehavior.opaque,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: 30,
                      horizontal: wide ? 48 : 26,
                    ),
                    child: wide
                        ? ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 930),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Center(
                                    child: _art(
                                      context,
                                      math.min(465, (box.maxWidth - 480)),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 52),
                                SizedBox(
                                  width: 330,
                                  child: _content(context, true),
                                ),
                              ],
                            ),
                          )
                        : ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _art(
                                  context,
                                  math
                                      .min(
                                        box.maxWidth - 60,
                                        box.maxHeight * .31,
                                      )
                                      .clamp(115, 255)
                                      .toDouble(),
                                ),
                                const SizedBox(height: 20),
                                _content(context, false),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

/// Three tangential families converge at the paper plane.
class _Orbit extends CustomPainter {
  const _Orbit(this.t, this.ink, this.line);
  final double t;
  final Color ink, line;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    canvas.translate(r, r);
    canvas.rotate((1 - t) * .65);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .85
      ..color = line;
    for (final k in [.47, .82]) {
      canvas.drawCircle(Offset.zero, r * k, pen);
    }
    for (var i = 0; i < 36; i++) {
      final a = math.pi * i / 18;
      canvas.drawLine(
        Offset.fromDirection(a, .9 * r),
        Offset.fromDirection(a, r * (i % 3 == 0 ? .97 : .925)),
        pen,
      );
    }
    for (var i = 0; i < 25; i++) {
      final u = i / 24;
      canvas.save();
      canvas.rotate(-.8 + 1.9 * u * t);
      pen.color = ink.withValues(alpha: .19 + .63 * u);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: 1.64 * r,
          height: r * (.48 + .38 * u),
        ),
        pen,
      );
      canvas.restore();
    }
    canvas.drawCircle(
      Offset.fromDirection(-.8, .82 * r),
      r * .041,
      Paint()..color = fire,
    );
  }

  @override
  bool shouldRepaint(_Orbit old) =>
      old.t != t || old.ink != ink || old.line != line;
}
