import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'motion.dart';
import 'tint.dart';

/// How far the phone leans sideways, as the slope of a level liquid on its
/// screen. Off unless [on] was called, so tests need no phone.
abstract final class Lean {
  static Stream<double>? stream;

  static void on() => stream = accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).map((e) {
    final upright = math.sqrt(e.x * e.x + e.y * e.y) / 9.81;
    // Flat on a table there is no sideways, so the liquid lies still.
    final sure = ((upright - .25) / .35).clamp(0.0, 1.0);
    return (e.x / math.max(e.y.abs(), 3)).clamp(-.55, .55) * sure;
  }).handleError((_) => 0.0);
}

/// The surface of a liquid: a row of springs that pull on their neighbours.
/// Heights are pixels away from the resting line, up being negative.
class Slosh {
  Slosh([this.count = 44]) : _h = Float64List(count), _v = Float64List(count);
  final int count;
  final Float64List _h, _v;
  double _owed = 0;

  static const _pull = 42.0, _drag = 2.5, _join = 950.0, _step = 1 / 120;

  /// Pushes the surface around [x], from 0 to 1.
  void push(double x, double speed, {double width = .08}) {
    for (var i = 0; i < count; i++) {
      final d = (i / (count - 1) - x) / width;
      _v[i] += speed * math.exp(-d * d);
    }
  }

  /// Tips the whole surface, as when the tank is put down hard.
  void tip(double speed) {
    for (var i = 0; i < count; i++) {
      _v[i] += speed * (i / (count - 1) * 2 - 1);
    }
  }

  /// Moves on by [dt] seconds. False once it lies still.
  bool run(double dt) {
    _owed = math.min(_owed + dt, .05);
    while (_owed >= _step) {
      _owed -= _step;
      for (var i = 0; i < count; i++) {
        final l = _h[math.max(0, i - 1)], r = _h[math.min(count - 1, i + 1)];
        _v[i] += (-_pull * _h[i] - _drag * _v[i] + _join * (l + r - 2 * _h[i])) * _step;
      }
      var mean = 0.0;
      for (var i = 0; i < count; i++) {
        mean += _h[i] += _v[i] * _step;
      }
      mean /= count; // no liquid is lost
      for (var i = 0; i < count; i++) {
        _h[i] = (_h[i] - mean).clamp(-46, 46);
      }
    }
    for (var i = 0; i < count; i++) {
      if (_h[i].abs() > .25 || _v[i].abs() > 2.5) return true;
    }
    _h.fillRange(0, count, 0);
    _v.fillRange(0, count, 0);
    return false;
  }

  double at(double x) {
    final p = x.clamp(0, 1) * (count - 1), i = p.floor(), j = math.min(i + 1, count - 1);
    return _h[i] + (_h[j] - _h[i]) * (p - i);
  }

  /// Everything under the surface when it rests at [y] and leans by [slope].
  Path path(Size size, double y, {double slope = 0, double part = 1}) {
    final path = Path()..moveTo(0, size.height);
    for (var i = 0; i < count; i++) {
      final x = size.width * i / (count - 1);
      path.lineTo(x, y + _h[i] * part + slope * (x - size.width / 2));
    }
    return path
      ..lineTo(size.width, size.height)
      ..close();
  }
}

/// A rolling wave across the whole screen, [level] high from 0 to 1.
Path wave(Size size, double level, {double phase = 0, double height = 14}) {
  final swell = height * math.sin(math.pi * level.clamp(0, 1)).clamp(.0, 1), y = size.height * (1 - level) ;
  final path = Path()..moveTo(0, size.height + 1);
  for (var i = 0; i <= 28; i++) {
    final a = i / 28;
    path.lineTo(size.width * a, y + swell * (math.sin(a * 5.2 + phase) + .5 * math.sin(a * 9.1 - phase * 1.4)));
  }
  return path
    ..lineTo(size.width, size.height + 1)
    ..close();
}

/// Cuts a page to the part under a wave, for turning one page into another.
class UnderWave extends CustomClipper<Path> {
  UnderWave(this.level) : super(reclip: level);
  final Animation<double> level;
  @override
  Path getClip(Size size) => level.value >= 1 ? (Path()..addRect(Offset.zero & size)) : wave(size, level.value, phase: level.value * 7, height: 18);
  @override
  bool shouldReclip(UnderWave old) => old.level != level;
}

/// The app opens full of fuel, which then drains away. The same wave covers
/// the change from the first questions to the map, and back.
class Curtain extends StatefulWidget {
  const Curtain({super.key, required this.child});
  final Widget child;

  static CurtainState? maybeOf(BuildContext context) => context.findAncestorStateOfType<CurtainState>();

  @override
  State<Curtain> createState() => CurtainState();
}

class CurtainState extends State<Curtain> with SingleTickerProviderStateMixin {
  late final _level = AnimationController(vsync: this, value: 1);
  bool _showing = true;

  @override
  void initState() {
    super.initState();
    unawaited(_drain(const Duration(milliseconds: 420)));
  }

  Future<void> _drain(Duration wait) async {
    // Give the page underneath its first frames, so the wave runs smoothly.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await Future<void>.delayed(wait);
    if (!mounted) return;
    if (!Move.still(context)) {
      await _level.animateTo(0, duration: const Duration(milliseconds: 950), curve: const Cubic(.5, 0, .3, 1));
    }
    if (mounted) setState(() => _showing = false);
  }

  /// Fills the screen, changes what is under it, and drains again.
  Future<void> change(VoidCallback swap) async {
    if (Move.still(context)) return swap();
    _level.value = 0;
    setState(() => _showing = true);
    await _level.animateTo(1, duration: const Duration(milliseconds: 620), curve: const Cubic(.4, 0, .3, 1));
    swap();
    unawaited(_drain(const Duration(milliseconds: 260)));
  }

  @override
  void dispose() {
    _level.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (_showing) IgnorePointer(child: ExcludeSemantics(child: RepaintBoundary(child: CustomPaint(painter: _CurtainPainter(_level))))),
    ],
  );
}

class _CurtainPainter extends CustomPainter {
  _CurtainPainter(this.level) : super(repaint: level);
  final Animation<double> level;

  @override
  void paint(Canvas canvas, Size size) {
    final v = level.value;
    if (v <= 0) return;
    final front = v >= 1 ? (Path()..addRect(Offset.zero & size)) : wave(size, v * 1.04 - .02, phase: v * 9, height: 20);
    if (v < 1) canvas.drawPath(wave(size, v * 1.04 + .012, phase: 2 - v * 7, height: 26), Paint()..color = Tint.petrolUp);
    canvas
      ..drawPath(front, Paint()..color = Tint.petrol)
      ..save()
      ..clipPath(front);
    // The sign stands still, so the fuel is seen to go down past it.
    paintLogo(canvas, size.center(Offset.zero), 1);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CurtainPainter old) => false;
}

/// Karga's sign, centred as Android shows it while the app starts.
void paintLogo(Canvas canvas, Offset center, double scale) {
  final yellow = Paint()..color = Tint.cheap;
  canvas
    ..save()
    ..translate(center.dx, center.dy)
    ..scale(scale * 288 / 108)
    ..translate(-54, -54)
    ..drawRRect(RRect.fromLTRBR(32, 28, 76, 70, const Radius.circular(5)), yellow)
    ..drawRect(const Rect.fromLTWH(50, 69, 8, 15), yellow)
    ..drawPath(
      Path()..addPolygon(const [
        Offset(42, 36), Offset(49.6, 36), Offset(49.6, 47.2), Offset(59, 36), Offset(68, 36), Offset(57.6, 47.9), //
        Offset(68.6, 62), Offset(59.3, 62), Offset(52.4, 52.8), Offset(49.6, 55.9), Offset(49.6, 62), Offset(42, 62),
      ], true),
      Paint()..color = Tint.petrol,
    )
    ..restore();
}
