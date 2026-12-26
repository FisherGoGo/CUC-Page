import 'package:cuc_page/shared/theme/visual.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const _window = MethodChannel('cn.cuchelper/window');

bool get windowsDesktop => defaultTargetPlatform == TargetPlatform.windows;

/// A background hit target lets the foreground tabs, search and date picker
/// receive normal taps without competing with a double-click recognizer.
Widget windowDragArea(Widget child) {
  if (!windowsDesktop) return child;
  return Stack(
    fit: StackFit.passthrough,
    children: [
      const Positioned.fill(child: _WindowGrip()),
      child,
    ],
  );
}

class _WindowGrip extends StatelessWidget {
  const _WindowGrip();

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onPanStart: (_) => _window.invokeMethod<void>('move'),
    onDoubleTap: () => _window.invokeMethod<void>('toggleMaximize'),
    onSecondaryTapUp: (_) => _window.invokeMethod<void>('menu'),
  );
}

/// Keep the caption controls usable above dialogs, including before login.
class DesktopFrame extends StatefulWidget {
  const DesktopFrame({super.key, required this.child});
  final Widget child;

  static const headerHeight = 92.0;
  static const controlsInset = 174.0;

  @override
  State<DesktopFrame> createState() => _DesktopFrameState();
}

class _DesktopFrameState extends State<DesktopFrame> {
  bool maximized = false;

  @override
  void initState() {
    super.initState();
    _window.setMethodCallHandler((call) async {
      if (call.method == 'maximized') _update(call.arguments as bool);
    });
    _window.invokeMethod<bool>('maximized').then(_update);
  }

  void _update(bool? value) {
    if (mounted && value != null && maximized != value) {
      setState(() => maximized = value);
    }
  }

  @override
  void dispose() {
    _window.setMethodCallHandler(null);
    super.dispose();
  }

  Widget _control(String label, String glyph, String method) {
    final close = method == 'close';
    bool active(Set<WidgetState> states) =>
        states.contains(WidgetState.hovered) ||
        states.contains(WidgetState.pressed);
    return Tooltip(
      message: label,
      waitDuration: const Duration(milliseconds: 520),
      child: TextButton(
        style: ButtonStyle(
          visualDensity: VisualDensity.standard,
          minimumSize: const WidgetStatePropertyAll(Size(44, 38)),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                close && active(states) ? Colors.white : context.c.onSurface,
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => active(states)
                ? (close
                      ? const Color(0xffc42b1c)
                      : context.c.surfaceContainerHigh)
                : states.contains(WidgetState.focused)
                ? context.c.primaryContainer
                : Colors.transparent,
          ),
        ),
        onPressed: () => _window.invokeMethod<void>(method),
        child: ExcludeSemantics(
          child: Text(
            glyph,
            textScaler: TextScaler.noScaling,
            style: const TextStyle(
              fontFamily: 'Segoe Fluent Icons',
              fontFamilyFallback: ['Segoe MDL2 Assets'],
              fontSize: 13,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 850;
    final height = compact ? 48.0 : DesktopFrame.headerHeight;
    return Overlay.wrap(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: context.c.surface,
            child: Padding(
              padding: EdgeInsets.only(top: compact ? height : 0),
              child: widget.child,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: compact ? height : 16,
            child: const _WindowGrip(),
          ),
          Positioned(
            top: 0,
            right: 0,
            height: height,
            child: windowDragArea(
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!compact) ...[
                      SizedBox(
                        width: 1,
                        height: 20,
                        child: ColoredBox(color: context.line),
                      ),
                      const SizedBox(width: 12),
                    ],
                    _control('最小化', '\ue921', 'minimize'),
                    _control(
                      maximized ? '还原窗口' : '最大化',
                      maximized ? '\ue923' : '\ue922',
                      'toggleMaximize',
                    ),
                    _control('关闭窗口', '\ue8bb', 'close'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
