import 'package:flutter/material.dart';

import 'motion.dart';
import 'tint.dart';

/// Digits on wheels, like the counter on a gas pump. They roll up when the
/// number rises and down when it falls, and can be interrupted at any point.
///
/// Rolling only repaints: the space it takes is that of the final number.
class Meter extends StatefulWidget {
  const Meter(
    this.text, {
    super.key,
    required this.size,
    required this.weight,
    required this.color,
    this.fill,
    this.inks,
    this.rollIn = false,
    this.wait = Duration.zero,
    this.align = Alignment.center,
    this.label,
  });

  final String text;
  final double size, weight;
  final Color color;

  /// What is behind a hollow number. Null for a solid one.
  final Color? fill;

  /// A colour for each character, instead of [color].
  final List<Color>? inks;

  /// Start from zero the first time.
  final bool rollIn;
  final Duration wait;
  final Alignment align;

  /// What a screen reader says, if not [text].
  final String? label;

  @override
  State<Meter> createState() => _MeterState();
}

/// One character. Digits have a position that may run past 9 or below 0.
class _Wheel {
  const _Wheel(this.sign, [this.from = 0, this.to = 0, this.end = 1]);
  final String? sign;
  final double from, to;

  /// When in the run it stops. The left wheels stop first.
  final double end;

  static const _curve = Cubic(.25, .6, .2, 1);
  double at(double t) => t >= end ? to : from + (to - from) * _curve.transform(t / end);
}

class _MeterState extends State<Meter> with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this, value: 1);
  List<_Wheel> _wheels = const []; // from right to left, so 99 and 100 line up
  double _fromWeight = 0, _late = 0;

  double get _t => _late >= 1 ? 1 : ((_run.value - _late) / (1 - _late)).clamp(0, 1);
  double get _weight {
    final w = _fromWeight + (widget.weight - _fromWeight) * Move.settle.transform(_t);
    return _t == 1 ? widget.weight : (w / 15).round() * 15; // few enough steps to draw each once
  }

  static double _number(String s) => double.tryParse(s.replaceAll(RegExp('[^0-9.]'), '')) ?? 0;

  void _start(Duration run, [Duration wait = Duration.zero]) {
    final total = run + wait;
    _late = wait.inMicroseconds / total.inMicroseconds;
    _run
      ..duration = total
      ..forward(from: 0);
  }

  /// Turns the wheels toward [widget.text] from wherever they are.
  void _aim({required bool up, bool nearest = false, bool spin = false}) {
    final was = _wheels, t = _t, chars = widget.text.characters.toList().reversed.toList();
    final digits = chars.where((c) => _digit(c) != null).length;
    var fromRight = 0;
    _wheels = [
      for (final (i, c) in chars.indexed)
        if (_digit(c) case final d?)
          () {
            final from = i < was.length && was[i].sign == null ? was[i].at(t) % 10 : 0.0, left = digits - 1 - fromRight++;
            var to = d;
            if (nearest) {
              if (to - from > 5) to -= 10;
              if (from - to > 5) to += 10;
            } else if (up) {
              if (to < from - .001) to += 10;
            } else if (to > from + .001) {
              to -= 10;
            }
            if (spin) to += 10.0 * left; // the cents run furthest, as on a pump
            return _Wheel(null, from, to, digits < 2 ? 1 : .55 + .45 * left / (digits - 1));
          }()
        else
          _Wheel(c),
    ];
  }

  static double? _digit(String c) {
    final d = c.codeUnitAt(0) - 48;
    return c.length == 1 && d >= 0 && d <= 9 ? d.toDouble() : null;
  }

  /// What the wheels say right now, for tests.
  String get reading => [for (final w in _wheels.reversed) w.sign ?? '${w.at(_t).round() % 10}'].join();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_wheels.isNotEmpty) return;
    final roll = widget.rollIn && !Move.still(context);
    _aim(up: true, spin: roll);
    _fromWeight = roll ? 400 : widget.weight;
    if (roll) _start(const Duration(milliseconds: 1000), widget.wait);
  }

  @override
  void didUpdateWidget(Meter old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text && old.weight == widget.weight) return;
    final running = _run.isAnimating, w = _t == 1 ? old.weight : _fromWeight + (old.weight - _fromWeight) * Move.settle.transform(_t);
    _aim(up: _number(widget.text) >= _number(old.text), nearest: running);
    _fromWeight = w;
    if (Move.still(context)) {
      _run.value = 1;
    } else {
      // Under a moving finger the number has to keep up.
      _start(running ? const Duration(milliseconds: 260) : Move.roll);
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zero = _glyph('0', widget.size, widget.weight, widget.color);
    var width = 0.0;
    for (final c in widget.text.characters) {
      width += _digit(c) == null ? _glyph(c, widget.size, widget.weight, widget.color).width : zero.width;
    }
    return Semantics(
      label: widget.label ?? widget.text,
      child: CustomPaint(size: Size(width, zero.height), painter: _MeterPainter(this, _run)),
    );
  }
}

final _glyphs = <(String, double, double, Color, double), TextPainter>{};

TextPainter _glyph(String c, double size, double weight, Color color, [double line = 0]) {
  if (_glyphs.length > 1500) _glyphs.clear();
  return _glyphs[(c, size, weight, color, line)] ??= TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: c,
      style: line == 0
          ? figures(size, weight: weight, color: color)
          : figures(
              size,
              weight: weight,
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = line
                ..strokeJoin = StrokeJoin.round
                ..color = color,
            ),
    ),
  )..layout();
}

class _MeterPainter extends CustomPainter {
  _MeterPainter(this.s, Animation<double> run) : super(repaint: run);
  final _MeterState s;

  @override
  void paint(Canvas canvas, Size box) {
    final m = s.widget, t = s._t, weight = s._weight, wheels = s._wheels, n = wheels.length;
    Color ink(int left) => m.inks != null && left < m.inks!.length ? m.inks![left] : m.color;
    final zero = _glyph('0', m.size, weight, m.color), h = zero.height;
    double wide(_Wheel w) => w.sign == null ? zero.width : _glyph(w.sign!, m.size, weight, m.color).width;
    final total = wheels.fold(0.0, (sum, w) => sum + wide(w));
    var x = (box.width - total) * (m.align.x + 1) / 2;
    final y = (box.height - h) * (m.align.y + 1) / 2;

    void put(String c, double dy, Color color) {
      if (m.fill case final fill?) {
        _glyph(c, m.size, weight, color, m.size * .055).paint(canvas, Offset(x, y + dy));
        _glyph(c, m.size, weight, fill).paint(canvas, Offset(x, y + dy));
      } else {
        _glyph(c, m.size, weight, color).paint(canvas, Offset(x, y + dy));
      }
    }

    if (t < 1) {
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(x - m.size * .1, y, total + m.size * .2, h));
    }
    for (var i = n - 1; i >= 0; i--) {
      final w = wheels[i], color = ink(n - 1 - i);
      if (w.sign case final sign?) {
        put(sign, 0, color);
      } else {
        final at = w.at(t), low = at.floor(), part = at - low;
        put('${low % 10}', -part * h, color);
        if (part > .001) put('${(low + 1) % 10}', (1 - part) * h, color);
      }
      x += wide(w);
    }
    if (t < 1) canvas.restore();
  }

  @override
  bool shouldRepaint(_MeterPainter old) => true;
}
