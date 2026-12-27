import 'dart:math' as math;

import 'package:cuc_page/shared/theme/visual.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// The vertical list may be too short to enter the gesture arena. Require a
/// horizontal start even then, and never turn a vertical scroll into a page flip.
class _PageDrag extends HorizontalDragGestureRecognizer {
  _PageDrag() {
    dragStartBehavior = DragStartBehavior.down;
    onlyAcceptDragOnThreshold = true;
  }

  Offset travel = Offset.zero;
  bool vertical = false;
  bool cancelled = false;
  int? _pointer;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      _pointer == null && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _pointer = event.pointer;
    travel = Offset.zero;
    vertical = cancelled = false;
    super.addAllowedPointer(event);
  }

  @override
  void addAllowedPointerPanZoom(PointerPanZoomStartEvent event) {
    _pointer = event.pointer;
    travel = Offset.zero;
    vertical = cancelled = false;
    super.addAllowedPointerPanZoom(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer == _pointer) {
      if (event is PointerCancelEvent) cancelled = true;
      if (event is PointerPanZoomUpdateEvent &&
          (event.scale != 1 || event.rotation != 0)) {
        cancelled = true;
      }
      travel += event is PointerPanZoomUpdateEvent
          ? event.panDelta
          : event.delta;
      if (travel.dy.abs() >= 12 && travel.dx.abs() < travel.dy.abs() * 1.45) {
        vertical = true;
      }
    }
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind kind,
    double? slop,
  ) => !vertical && super.hasSufficientGlobalDistanceToAccept(kind, slop);

  @override
  void didStopTrackingLastPointer(int pointer) {
    super.didStopTrackingLastPointer(pointer);
    _pointer = null;
  }
}

/// One drag moves by one calendar unit, irrespective of how fast it ends.
/// The date strip can participate in the gesture without moving with the lists.
class CalendarPager extends StatefulWidget {
  const CalendarPager({
    super.key,
    required this.day,
    required this.available,
    required this.onSelect,
    required this.page,
    this.header,
    this.step = 1,
  });

  final int day, step;
  final bool Function(int day) available;
  final ValueChanged<int> onSelect;
  final Widget Function(int day) page;
  final Widget? header;

  @override
  State<CalendarPager> createState() => _CalendarPagerState();
}

class _CalendarPagerState extends State<CalendarPager>
    with SingleTickerProviderStateMixin {
  late final _slide = AnimationController.unbounded(vsync: this);
  bool _still = false;
  int? _other;
  double _width = 1;
  double _origin = 0;
  int? _dragDay;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = context.still;
    if (_still) _slide.value = 0;
  }

  @override
  void didUpdateWidget(CalendarPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.day == oldWidget.day && widget.step == oldWidget.step) return;
    _dragDay = null;
    if (_still ||
        oldWidget.step != widget.step ||
        !widget.available(oldWidget.day)) {
      _slide.value = 0;
      return;
    }
    _other = oldWidget.day;
    final direction = (widget.day - oldWidget.day).sign;
    // Keep both lists under the finger when the model changes ownership.
    _slide.value = direction * (1 - (_slide.value * -direction).clamp(0, 1));
    _settle();
  }

  void _settle() {
    if (_still || _slide.value.abs() < .001) {
      _slide.value = 0;
      return;
    }
    _slide.animateTo(
      0,
      duration: Duration(
        milliseconds: 125 + (_slide.value.abs() * 115).round(),
      ),
      curve: Curves.easeOutCubic,
    );
  }

  void _update(_PageDrag gesture) {
    if (_dragDay != widget.day || _still) return;
    final offset = _origin + gesture.travel.dx / _width;
    final day = widget.day - offset.sign.toInt() * widget.step;
    final canMove =
        !gesture.vertical && !gesture.cancelled && widget.available(day);
    _other = canMove ? day : null;
    _slide.value = canMove
        ? offset.clamp(-1.0, 1.0)
        : (offset * .12).clamp(-.065, .065);
  }

  void _end(_PageDrag gesture, DragEndDetails details) {
    if (_dragDay != widget.day) return;
    _dragDay = null;
    final dx = gesture.travel.dx;
    final speed = details.primaryVelocity ?? 0;
    final far = dx.abs() >= math.min(_width * .22, 105);
    final flick = dx.abs() >= 44 && speed.abs() >= 550 && speed.sign == dx.sign;
    final target = widget.day - dx.sign.toInt() * widget.step;
    if (!gesture.cancelled &&
        !gesture.vertical &&
        (far || flick) &&
        widget.available(target)) {
      widget.onSelect(target);
    } else {
      _settle();
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _width = math.max(1, box.maxWidth);
      // Cache the adjacent lists only for this build. A data refresh gets
      // fresh widgets, and a handoff keeps the keyed scrollable in place.
      final pages = <int, Widget>{};
      Widget page(int day) => pages.putIfAbsent(day, () => widget.page(day));
      final content = ClipRect(
        child: AnimatedBuilder(
          animation: _slide,
          builder: (_, _) {
            final offset = _slide.value;
            final other = _other;
            Widget positioned(int day, double x) => FractionalTranslation(
              key: ValueKey(day),
              translation: Offset(x, 0),
              child: ExcludeSemantics(
                excluding: day != widget.day,
                child: IgnorePointer(
                  ignoring: day != widget.day,
                  child: RepaintBoundary(child: page(day)),
                ),
              ),
            );
            return Stack(
              fit: StackFit.expand,
              children: [
                positioned(widget.day, offset),
                if (offset != 0 && other != null && widget.available(other))
                  positioned(other, offset - offset.sign),
              ],
            );
          },
        ),
      );
      return RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: {
          _PageDrag: GestureRecognizerFactoryWithHandlers<_PageDrag>(
            _PageDrag.new,
            (g) {
              g
                ..gestureSettings = MediaQuery.gestureSettingsOf(context)
                ..onStart = (_) {
                  _slide.stop();
                  _origin = _slide.value;
                  _dragDay = widget.day;
                }
                ..onUpdate = (_) {
                  _update(g);
                }
                ..onEnd = (details) => _end(g, details);
            },
          ),
        },
        child: widget.header == null
            ? content
            : Column(
                children: [
                  widget.header!,
                  Expanded(child: content),
                ],
              ),
      );
    },
  );
}
