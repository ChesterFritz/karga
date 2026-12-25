import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../app_state.dart';
import '../data/settings.dart';
import 'motion.dart';

/// Day or night as the driver chose in Settings, or else as the phone has it.
/// The theme and `Tint.of` both read the phone's brightness, so it is changed
/// here, above both.
class ByLook extends StatelessWidget {
  const ByLook({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.of(context);
    return MediaQuery(
      data: phone.copyWith(
        platformBrightness: switch (AppScope.of(context).settings.look) {
          Look.phone => phone.platformBrightness,
          Look.day => Brightness.light,
          Look.night => Brightness.dark,
        },
      ),
      child: child,
    );
  }
}

/// Lets night fall, or day break, from the spot that was tapped: the old screen
/// stays up as a picture while the new one opens through it in a growing circle.
class Dusk extends StatefulWidget {
  const Dusk({super.key, required this.child});
  final Widget child;

  static void change(BuildContext context, Offset from, VoidCallback swap) {
    final dusk = context.findAncestorStateOfType<_DuskState>();
    dusk == null ? swap() : dusk._change(from, swap);
  }

  @override
  State<Dusk> createState() => _DuskState();
}

class _DuskState extends State<Dusk> with SingleTickerProviderStateMixin {
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  final _page = GlobalKey();
  ui.Image? _old;
  Offset _from = Offset.zero;

  Future<void> _change(Offset from, VoidCallback swap) async {
    if (Move.still(context)) return swap();
    await WidgetsBinding.instance.endOfFrame; // a picture can only be taken of a finished screen
    if (!mounted) return;
    final page = _page.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final picture = page.toImageSync(pixelRatio: MediaQuery.devicePixelRatioOf(context));
    _open.value = 0;
    setState(() {
      _old?.dispose();
      _old = picture;
      _from = from;
    });
    swap();
    await WidgetsBinding.instance.endOfFrame; // drawing everything anew takes a moment, which must not eat the start
    if (!mounted || _old != picture) return;
    await _open.forward().orCancel.catchError((_) {}); // cut short by the next change
    if (!mounted || _old != picture) return;
    setState(() => _old = null);
    picture.dispose();
  }

  @override
  void dispose() {
    _open.dispose();
    _old?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(key: _page, child: widget.child),
      if (_old case final old?) IgnorePointer(child: CustomPaint(painter: _DuskPainter(old, _from, _open))),
    ],
  );
}

class _DuskPainter extends CustomPainter {
  _DuskPainter(this.old, this.from, this.open) : super(repaint: open);
  final ui.Image old;
  final Offset from;
  final Animation<double> open;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final far = [all.topLeft, all.topRight, all.bottomLeft, all.bottomRight].map((c) => (c - from).distance).reduce((a, b) => a > b ? a : b);
    canvas
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(all)
          ..addOval(Rect.fromCircle(center: from, radius: far * Curves.easeInOutCubic.transform(open.value))),
      )
      ..drawImageRect(old, Offset.zero & Size(old.width.toDouble(), old.height.toDouble()), all, Paint());
  }

  @override
  bool shouldRepaint(_DuskPainter o) => o.old != old;
}
