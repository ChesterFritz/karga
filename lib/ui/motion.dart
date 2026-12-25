import 'package:flutter/material.dart';

import '../data/saver.dart';
import 'tint.dart';

/// One rhythm for every movement. Things arrive fast and settle softly, and
/// nothing bounces. When the phone asks for less motion, or saves battery,
/// everything just appears.
abstract final class Move {
  static const touch = Duration(milliseconds: 110);
  static const change = Duration(milliseconds: 420);
  static const roll = Duration(milliseconds: 620);
  static const open = Duration(milliseconds: 460);
  static const close = Duration(milliseconds: 320);
  static const settle = Cubic(.2, .85, .25, 1);

  static bool still(BuildContext context) => MediaQuery.disableAnimationsOf(context);
  static Duration of(BuildContext context, Duration d) => still(context) ? Duration.zero : d;
}

/// Asks everything below it to keep still while the phone saves battery.
class StillWhenSaving extends StatelessWidget {
  const StillWhenSaving({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: saver,
    child: child,
    builder: (context, saving, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: saving || Move.still(context)),
      child: child!,
    ),
  );
}

/// Gives a little under the finger.
class Press extends StatefulWidget {
  const Press({super.key, required this.child, this.on = true, this.depth = .96});
  final Widget child;
  final bool on;
  final double depth;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;
  void _set(bool v) => _down == v ? null : setState(() => _down = v);

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(widget.on),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down && !Move.still(context) ? widget.depth : 1,
      duration: _down ? Move.touch : Move.of(context, const Duration(milliseconds: 260)),
      curve: Move.settle,
      child: widget.child,
    ),
  );
}

/// Rises into place once, a moment after the one before it.
class Arrive extends StatelessWidget {
  const Arrive({super.key, required this.order, required this.child, this.wait = 0, this.rise = 20});
  final int order, wait;
  final double rise;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Move.still(context)) return child;
    final late = wait + order.clamp(0, 12) * 40, total = late + Move.change.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(late / total, 1, curve: Move.settle),
      child: child,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, rise * (1 - v)), child: child),
      ),
    );
  }
}

/// A slat that swings down from its top edge, like a roadside board being set.
class Swing extends StatelessWidget {
  const Swing({super.key, required this.order, required this.child, this.wait = 0});
  final int order, wait;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Move.still(context)) return child;
    const swing = 520;
    final late = wait + order * 65, total = late + swing;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(late / total, 1, curve: Move.settle),
      child: child,
      builder: (context, v, child) => Opacity(
        opacity: (v * 2.5).clamp(0, 1),
        child: Transform(
          alignment: Alignment.topCenter,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .0014)
            ..rotateX((1 - v) * -1.25),
          child: child,
        ),
      ),
    );
  }
}

/// A band of light that passes over once: when it first shows, or when [trigger] changes.
class Sheen extends StatefulWidget {
  const Sheen({super.key, required this.child, this.trigger, this.atStart = false, this.wait = Duration.zero, this.strength = .3});
  final Widget child;
  final Object? trigger;
  final bool atStart;
  final Duration wait;
  final double strength;

  @override
  State<Sheen> createState() => _SheenState();
}

class _SheenState extends State<Sheen> with SingleTickerProviderStateMixin {
  static const _pass = Duration(milliseconds: 750);
  late final _run = AnimationController(vsync: this);
  double _late = 0;

  void _go(Duration wait) {
    if (Move.still(context)) return;
    final total = wait + _pass;
    _late = wait.inMicroseconds / total.inMicroseconds;
    _run
      ..duration = total
      ..forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    if (widget.atStart) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _go(widget.wait) : null);
  }

  @override
  void didUpdateWidget(Sheen old) {
    super.didUpdateWidget(old);
    if (old.trigger != null && widget.trigger != null && old.trigger != widget.trigger) _go(Duration.zero);
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(foregroundPainter: _SheenPainter(this, _run), child: widget.child);
}

class _SheenPainter extends CustomPainter {
  _SheenPainter(this.s, Animation<double> run) : super(repaint: run);
  final _SheenState s;

  @override
  void paint(Canvas canvas, Size size) {
    final v = s._late >= 1 ? 1.0 : (s._run.value - s._late) / (1 - s._late);
    if (v <= 0 || v >= 1 || !s._run.isAnimating) return;
    final wide = size.width * .45, x = -wide - size.height + (size.width + 2 * wide + size.height) * Curves.easeInOut.transform(v);
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..skew(-.35, 0);
    final band = Rect.fromLTWH(x + size.height * .35, 0, wide, size.height);
    final light = Colors.white.withValues(alpha: widget.strength), none = Colors.white.withValues(alpha: 0);
    canvas
      ..drawRect(band, Paint()..shader = LinearGradient(colors: [none, light, none]).createShader(band))
      ..restore();
  }

  Sheen get widget => s.widget;

  @override
  bool shouldRepaint(_SheenPainter old) => false;
}

/// A short "no" from side to side, each time [count] goes up.
class Shake extends StatelessWidget {
  const Shake({super.key, required this.count, required this.child});
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: count.toDouble()),
    duration: Move.of(context, Move.change),
    child: child,
    builder: (context, v, child) {
      final t = v - v.floorToDouble();
      return Transform.translate(offset: Offset(t == 0 ? 0 : _wave(t) * 14 * (1 - t), 0), child: child);
    },
  );

  static double _wave(double t) => const [0.0, 1.0, -1.0, .8, -.6, .3, 0.0][(t * 6).round()];
}

/// Where a widget is on the screen, for a page to grow out of.
Rect? placeOf(BuildContext context) {
  final box = context.findRenderObject();
  return box is RenderBox && box.hasSize && box.attached ? box.localToGlobal(Offset.zero) & box.size : null;
}

/// A page that grows out of what was tapped, and goes back into it.
class GrowRoute<T> extends PageRoute<T> {
  GrowRoute({required this.builder, this.color, this.from, this.fromColor});
  final WidgetBuilder builder;

  /// The new page's colour, and that of the thing it grows from. Left out, it is
  /// the usual page colour, which may turn dark while the page is open.
  final Color? color, fromColor;
  final Rect? from;

  bool get _still => navigator != null && Move.still(navigator!.context);

  @override
  Duration get transitionDuration => _still ? Duration.zero : Move.open;
  @override
  Duration get reverseTransitionDuration => _still ? Duration.zero : Move.close;
  @override
  bool get maintainState => true;
  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      Semantics(scopesRoute: true, explicitChildNodes: true, child: builder(context));

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final page = RepaintBoundary(child: child), color = this.color ?? Tint.of(context).canvas;
    return LayoutBuilder(
      builder: (context, box) {
        final full = Offset.zero & box.biggest;
        final start = from ?? Rect.fromLTWH(20, full.height * .7, full.width - 40, 72);
        return Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: FadeTransition(
                opacity: animation.drive(Tween(begin: 0, end: .32)),
                child: const ColoredBox(color: Color(0xFF00181D)),
              ),
            ),
            AnimatedBuilder(
              animation: animation,
              child: page,
              builder: (context, page) {
                final t = Curves.fastOutSlowIn.transform(animation.value), r = Rect.lerp(start, full, t)!;
                return ClipRRect(
                  clipper: _Window(RRect.fromRectAndRadius(r, Radius.circular(t == 1 ? 0 : 12 + 16 * t * (1 - t) * 4))),
                  child: ColoredBox(
                    color: Color.lerp(fromColor ?? color, color, (t * 3).clamp(0, 1))!,
                    child: Opacity(
                      opacity: ((animation.value - .1) / .35).clamp(0, 1),
                      child: Transform(
                        transform: Matrix4.identity()
                          ..translateByDouble(r.left, r.top, 0, 1)
                          ..scaleByDouble(r.width / full.width, r.width / full.width, 1, 1),
                        child: page,
                      ),
                    ),
                  ),
                );
              },
            ),
            if (Theme.of(context).platform == TargetPlatform.iOS) Positioned(left: 0, top: 0, bottom: 0, width: 24, child: _EdgeSwipe(this)),
          ],
        );
      },
    );
  }

  void _drag(double part) => controller!.value -= part;

  void _drop(double speed) {
    if (!isCurrent) return;
    speed > 1 || (speed > -1 && controller!.value < .6) ? navigator!.pop() : controller!.forward();
  }
}

/// iPhone's swipe from the left edge, which a page of its own kind has to bring along.
class _EdgeSwipe extends StatelessWidget {
  const _EdgeSwipe(this.route);
  final GrowRoute<dynamic> route;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (d) => route._drag(d.delta.dx / w),
      onHorizontalDragEnd: (d) => route._drop(d.velocity.pixelsPerSecond.dx / w),
      onHorizontalDragCancel: () => route._drop(0),
    );
  }
}

class _Window extends CustomClipper<RRect> {
  const _Window(this.r);
  final RRect r;
  @override
  RRect getClip(Size size) => r;
  @override
  bool shouldReclip(_Window old) => old.r != r;
}
