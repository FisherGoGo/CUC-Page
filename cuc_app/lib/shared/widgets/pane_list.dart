import 'package:cuc_page/shared/widgets/desktop_frame.dart';
import 'package:flutter/widgets.dart';

/// Give each pane its own offset and keep drag, touch and scrollbar behavior
/// with Flutter. Only discrete Windows wheel steps need interpolation.
class PaneList extends StatefulWidget {
  const PaneList({
    super.key,
    required this.children,
    this.padding,
    this.primary,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final bool? primary;

  @override
  State<PaneList> createState() => _PaneListState();
}

class _PaneListState extends State<PaneList> {
  final wheel = windowsDesktop ? _WheelController() : null;

  @override
  void dispose() {
    wheel?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    wheel?.reduced = MediaQuery.disableAnimationsOf(context);
    return ListView(
      controller: wheel,
      primary: widget.primary,
      padding: widget.padding,
      children: widget.children,
    );
  }
}

class _WheelController extends ScrollController {
  bool reduced = false;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _WheelPosition(
    physics: physics,
    context: context,
    oldPosition: oldPosition,
    controller: this,
  );
}

class _WheelPosition extends ScrollPositionWithSingleContext {
  _WheelPosition({
    required super.physics,
    required super.context,
    super.oldPosition,
    required this.controller,
  });

  final _WheelController controller;
  double? _target;

  @override
  void beginActivity(ScrollActivity? newActivity) {
    // Drop any unfinished wheel travel as soon as the user grabs the thumb,
    // a keyboard action scrolls, or a programmatic jump takes over.
    _target = null;
    super.beginActivity(newActivity);
  }

  @override
  void pointerScroll(double delta) {
    if (controller.reduced || delta.abs() < 12) {
      super.pointerScroll(delta);
      return;
    }
    final pending = _target ?? pixels;
    final start = (pending - pixels) * delta > 0 ? pending : pixels;
    final end = (start + delta).clamp(minScrollExtent, maxScrollExtent);
    animateTo(
      end,
      duration: const Duration(milliseconds: 145),
      curve: Curves.easeOutCubic,
    );
    _target = end;
  }
}
