import 'package:cuc_page/core/storage/app_preferences.dart';
import 'package:material_ui/material_ui.dart';

const blue = Color(0xFF244BEC);
const fire = Color(0xFFF04B19);
const curve = Curves.easeOutCubic;
const gap = SizedBox(width: 8, height: 8);
const ease = Duration(milliseconds: 230);
const tabular = [FontFeature.tabularFigures()];

extension Design on BuildContext {
  ColorScheme get c => Theme.of(this).colorScheme;
  bool get night => c.brightness == Brightness.dark;
  bool get still => MediaQuery.disableAnimationsOf(this);
  Color get muted => c.onSurfaceVariant;
  Color get line => c.outlineVariant;
  Color get red => night ? const Color(0xFFFF9E77) : const Color(0xFFC63E1C);
  Color colorOf(int i) {
    if (i < 0) return c.primary;
    const day = [
      0xff236499,
      0xff6742b5,
      0xff167768,
      0xff244bec,
      0xffa45a15,
      0xffb03a60,
      0xff116e92,
    ];
    const dark = [
      0xff88caff,
      0xffc7afff,
      0xff87daca,
      0xffadc3ff,
      0xffffbf7c,
      0xffff9bb8,
      0xff88dcf6,
    ];
    return Color((night ? dark : day)[i % day.length]);
  }

  Color tint(Color color, [double opacity = .1]) => Color.alphaBlend(
    color.withValues(alpha: night ? opacity * 1.35 : opacity),
    c.surface,
  );
  AppPreferences get preferences => Store.of(this);
}

ThemeData design(bool dark) {
  final colors = ColorScheme.fromSeed(
    seedColor: fire,
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: dark ? const Color(0xFFFF8056) : const Color(0xffca390c),
    onPrimary: dark ? const Color(0xff24140f) : Colors.white,
    primaryContainer: dark ? const Color(0xff44261e) : const Color(0xfffff0ea),
    onPrimaryContainer: dark
        ? const Color(0xffffdbce)
        : const Color(0xffa32f0d),
    surface: dark ? const Color(0xff121315) : const Color(0xffffffff),
    surfaceContainerLow: dark
        ? const Color(0xff191b1e)
        : const Color(0xfff9f9fa),
    surfaceContainerHigh: dark
        ? const Color(0xff27292d)
        : const Color(0xfff3f3f5),
    onSurface: dark ? const Color(0xfff7f7f8) : const Color(0xff141519),
    onSurfaceVariant: dark ? const Color(0xffb6b9c3) : const Color(0xff535762),
    outlineVariant: dark ? const Color(0xff33353c) : const Color(0xffe3e4e8),
    outline: dark ? const Color(0xff797e89) : const Color(0xff898e98),
    surfaceTint: Colors.transparent,
  );
  return ThemeData(
    colorScheme: colors,
    useMaterial3: true,
    scaffoldBackgroundColor: colors.surface,
    fontFamily: 'Segoe UI',
    fontFamilyFallback: const [
      'Microsoft YaHei UI',
      'Microsoft YaHei',
      'Roboto',
      'Noto Sans CJK SC',
    ],
    dividerColor: colors.outlineVariant,
    scrollbarTheme: ScrollbarThemeData(
      thumbVisibility: const WidgetStatePropertyAll(false),
      trackVisibility: const WidgetStatePropertyAll(false),
      mainAxisMargin: 6,
      crossAxisMargin: 2,
      radius: const Radius.circular(6),
      thickness: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.dragged) ||
                states.contains(WidgetState.hovered)
            ? 6
            : 3,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => colors.onSurfaceVariant.withValues(
          alpha: states.contains(WidgetState.dragged)
              ? .65
              : states.contains(WidgetState.hovered)
              ? .46
              : .25,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        minimumSize: const Size(44, 44),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: colors.outlineVariant,
      space: 1,
      thickness: 1,
    ),
    splashFactory: InkRipple.splashFactory,
    hoverColor: colors.primary.withValues(alpha: .055),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

class Store extends InheritedNotifier<AppPreferences> {
  const Store({super.key, required super.child, required AppPreferences model})
    : super(notifier: model);
  static AppPreferences of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Store>()!.notifier!;
}

TextStyle style(
  double size, {
  Color? color,
  FontWeight weight = FontWeight.w500,
  double spacing = 0,
  double height = 1.38,
}) => TextStyle(
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: spacing,
  height: height,
  fontFeatures: tabular,
);
const bold = FontWeight.w700, semi = FontWeight.w600;
Widget small(
  String text,
  BuildContext context, {
  double size = 12,
  Color? color,
}) => Text(
  text,
  style: style(size, color: color ?? context.muted),
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
);

class Tap extends StatelessWidget {
  const Tap({
    super.key,
    required this.onTap,
    required this.child,
    this.radius = 8,
    this.fill,
    this.padding = EdgeInsets.zero,
    this.tip,
    this.onLongPress,
    this.border,
  });
  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final Color? fill;
  final EdgeInsetsGeometry padding;
  final String? tip;
  final VoidCallback? onLongPress;
  final BorderSide? border;
  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: border ?? BorderSide.none,
    );
    final content = Material(
      color: fill ?? Colors.transparent,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      animationDuration: context.still ? Duration.zero : ease,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        customBorder: shape,
        child: Padding(padding: padding, child: child),
      ),
    );
    return tip == null
        ? content
        : Tooltip(
            message: tip!,
            waitDuration: const Duration(milliseconds: 540),
            child: content,
          );
  }
}

class Tool extends StatelessWidget {
  const Tool(
    this.icon,
    this.label,
    this.action, {
    super.key,
    this.color,
    this.size = 21,
    this.box = 40,
    this.fill,
  });
  final IconData icon;
  final String label;
  final VoidCallback? action;
  final Color? color, fill;
  final double size, box;
  @override
  Widget build(BuildContext context) => Tap(
    tip: label,
    onTap: action,
    fill: fill,
    radius: 9,
    child: SizedBox.square(
      dimension: box,
      child: Icon(
        icon,
        size: size,
        color: action == null ? context.line : color ?? context.muted,
      ),
    ),
  );
}

class Choose extends StatelessWidget {
  const Choose(
    this.labels,
    this.index,
    this.choose, {
    super.key,
    this.stretched = false,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> choose;
  final bool stretched;
  @override
  Widget build(BuildContext context) {
    Widget button(int i) => Tap(
      onTap: () => choose(i),
      radius: 6,
      fill: index == i ? context.c.primaryContainer : null,
      padding: EdgeInsets.symmetric(
        vertical: 9,
        horizontal: stretched ? 2 : 13,
      ),
      child: Text(
        labels[i],
        textAlign: TextAlign.center,
        maxLines: 1,
        style: style(
          13,
          weight: index == i ? semi : FontWeight.w500,
          color: index == i ? context.c.primary : context.muted,
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: context.c.surfaceContainerLow,
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: stretched ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (int i = 0; i < labels.length; i++)
            if (stretched) Expanded(child: button(i)) else button(i),
        ],
      ),
    );
  }
}

class Swap extends StatelessWidget {
  const Swap({
    super.key,
    required this.child,
    required this.id,
    this.direction = 1,
    this.align = Alignment.centerLeft,
  });
  final Widget child;
  final Object id;
  final int direction;
  final Alignment align;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.still ? Duration.zero : const Duration(milliseconds: 285),
    reverseDuration: context.still
        ? Duration.zero
        : const Duration(milliseconds: 120),
    switchInCurve: curve,
    switchOutCurve: Curves.easeIn,
    layoutBuilder: (curr, prev) => Stack(
      alignment: align,
      children: [
        for (final p in prev) IgnorePointer(child: ExcludeSemantics(child: p)),
        ?curr,
      ],
    ),
    transitionBuilder: (child, a) => FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(
          begin: Offset(direction * .035, .009),
          end: Offset.zero,
        ).animate(a),
        child: child,
      ),
    ),
    child: KeyedSubtree(key: ValueKey(id), child: child),
  );
}

class PlaneMark extends StatelessWidget {
  const PlaneMark({super.key, this.size = 38});
  final double size;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _Mark());
}

class _Mark extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.scale(s.width / 29);
    canvas.translate(-5, -6);
    final p = Paint();
    canvas.drawPath(
      Path()
        ..moveTo(6, 19)
        ..lineTo(33, 7)
        ..lineTo(23, 33)
        ..lineTo(17, 23)
        ..lineTo(6, 19),
      p..color = fire,
    );
    canvas.drawPath(
      Path()
        ..moveTo(15, 22)
        ..lineTo(33, 7)
        ..lineTo(18, 24)
        ..lineTo(16, 29)
        ..close(),
      p..color = const Color(0xffffd4c2),
    );
  }

  @override
  bool shouldRepaint(_Mark old) => false;
}
