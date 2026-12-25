import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../data/prices.dart';
import '../data/settings.dart';
import '../ride/ride_control.dart';
import '../ui/liquid.dart';
import '../ui/meter.dart';
import '../ui/motion.dart';
import '../ui/tint.dart';
import '../ui/parts.dart';
import '../ui/words.dart';

enum _Field { size, left, budget }

/// The empty part of the tank is what you pay for.
class TankScreen extends StatefulWidget {
  const TankScreen({super.key, required this.offer});

  /// Whose price to use. Null when nothing is known nearby.
  final Offer? offer;

  @override
  State<TankScreen> createState() => _TankScreenState();
}

class _TankScreenState extends State<TankScreen> {
  _Field? _field;
  String _typed = '';

  AppState get _app => AppScope.read(context);
  Settings get _set => _app.settings;

  void _change(VoidCallback edit) {
    edit();
    _app.changed();
    ride.reload();
  }

  void _type(_Field f) => setState(() {
    _field = f;
    _typed = '';
  });

  String? get _problem {
    final v = double.tryParse(_typed);
    return switch (_field) {
      _Field.size => v != null && v >= 1 && v <= 300 ? null : 'Enter a tank size from 1 to 300 liters.',
      _Field.left => v != null && v <= _set.tank ? null : 'Your tank holds ${liters(_set.tank)}. Enter that or less.',
      _Field.budget => v != null && v >= 10 && v <= 20000 ? null : 'Enter an amount from ₱10 to ₱20,000.',
      null => null,
    };
  }

  void _save() {
    final v = double.parse(_typed);
    _change(
      () => switch (_field!) {
        _Field.size => _set.setVehicle('', v, motorcycle: v <= 20),
        _Field.left => _set.left = v,
        _Field.budget => _set.budget = v.round(),
      },
    );
    setState(() => _field = null);
  }

  void _key(String k) => setState(() {
    if (k == 'Delete') {
      if (_typed.isNotEmpty) _typed = _typed.substring(0, _typed.length - 1);
      return;
    }
    final next = (_typed + (k == '.' && _typed.isEmpty ? '0.' : k)).replaceFirst(RegExp(r'^0(?=\d)'), '');
    if (RegExp(_field == _Field.budget ? r'^\d{1,5}$' : r'^\d{1,3}(\.\d?)?$').hasMatch(next)) _typed = next;
  });

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), ink = Tint.of(context), s = app.settings, offer = widget.offer;
    return PopScope(
      canPop: _field == null,
      onPopInvokedWithResult: (done, _) {
        if (!done) setState(() => _field = null);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Align(alignment: Alignment.centerLeft, child: TextLink('Back', onTap: () => Navigator.maybePop(context))),
              ),
              if (_field == null) ...[
                _Result(offer: offer, settings: s, fuel: app.fuel),
                _Budgets(settings: s, onPick: (b) => _change(() => s.budget = b), onOther: () => _type(_Field.budget)),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: _field == _Field.budget
                    ? _box(_Field.budget, 'Amount to spend', '')
                    : Row(
                        children: [
                          Expanded(child: _box(_Field.size, s.vehicle.isEmpty ? 'Tank size' : s.vehicle, liters(s.tank))),
                          const SizedBox(width: 8),
                          Expanded(child: _box(_Field.left, 'Left in tank', liters(s.left))),
                        ],
                      ),
              ),
              if (_field == null)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: TankGauge(
                      tank: s.tank,
                      left: s.left,
                      after: offer == null || s.budget == null ? 1 : app.purchase(offer.price).levelAfter,
                      onChanged: (v) => _change(() => s.left = v),
                    ),
                  ),
                )
              else
                ..._typing(ink),
            ],
          ),
        ),
      ),
    );
  }

  Widget _box(_Field f, String label, String value) {
    final ink = Tint.of(context), on = _field == f, typed = _typed.isEmpty ? '0' : _typed;
    return Semantics(
      button: true,
      child: Material(
        color: on ? ink.canvas : ink.mist,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: on ? BorderSide(color: ink.text, width: 2.5) : BorderSide.none,
        ),
        child: InkWell(
          onTap: () => _type(f),
          customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: type(Txt.small, color: ink.soft)),
                Text(on ? (f == _Field.budget ? '₱$typed' : '$typed L') : value, style: type(Txt.lead, weight: Txt.strong, color: ink.text, height: 1.2)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _typing(Tint ink) {
    final bad = _problem, show = bad != null && _typed.isNotEmpty;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(
          show
              ? bad
              : switch (_field!) {
                  _Field.size => 'Pick yours, or type the liters.',
                  _Field.left => 'Type the liters shown on your dashboard.',
                  _Field.budget => 'How many pesos of gas?',
                },
          style: type(Txt.small, weight: show ? Txt.strong : Txt.plain, color: show ? ink.warn : ink.soft),
        ),
      ),
      Expanded(
        child: _field == _Field.size
            ? ListView(
                children: [
                  for (final v in [...motorcycles, ...cars])
                    VehicleRow(
                      v,
                      onTap: () {
                        _change(() => _set.setVehicle(v.name, v.tank, motorcycle: v.motorcycle));
                        setState(() => _field = null);
                      },
                    ),
                ],
              )
            : const SizedBox(),
      ),
      NumberPad(point: _field != _Field.budget, onKey: _key),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: BigButton('Save', onTap: bad == null ? _save : null),
      ),
    ];
  }
}

class VehicleRow extends StatelessWidget {
  const VehicleRow(this.vehicle, {super.key, required this.onTap});
  final Vehicle vehicle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: ink.rule))),
          child: Row(
            children: [
              Expanded(child: Text(vehicle.name, style: type(Txt.body, weight: Txt.strong, color: ink.text))),
              Text('${liters(vehicle.tank)} tank', style: type(Txt.small, color: ink.soft)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.offer, required this.settings, required this.fuel});
  final Offer? offer;
  final Settings settings;
  final Fuel fuel;

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context), o = offer, s = settings, full = s.tank - s.left < .05;
    if (o == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Text('No price from this week nearby yet, so there is nothing to calculate with.', style: type(Txt.body, weight: Txt.strong, color: ink.text)),
      );
    }
    final p = o.price, buy = Purchase.of(price: p.price, tank: s.tank, left: s.left, budget: s.budget);
    final at = '${fuel.label} at ${p.price.toStringAsFixed(2)}, ${o.station.brand}';
    final (title, note) = full
        ? ('Your tank is full', 'Nothing to buy.')
        : s.budget == null
        ? ('Cost of a full tank', '${liters(buy.liters)} of $at')
        : buy.overflows
        ? ('Your tank only has room for', '${liters(buy.liters)} of $at')
        : ('₱${pesos(s.budget!.toDouble())} gets you', '$at. Tank ends up ${(buy.levelAfter * 100).round()}% full.');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: type(Txt.body, weight: Txt.strong, color: ink.text)),
          const SizedBox(height: 8),
          SizedBox(
            height: 88,
            child: FittedBox(
              alignment: Alignment.centerLeft,
              child: MediaQuery.withNoTextScaling(
                child: s.budget == null || buy.overflows || full
                    ? Pesos(pesos(buy.pesos), size: 100, color: ink.text, rollIn: true)
                    : Meter(liters(buy.liters), size: 100, weight: 720, color: ink.text, align: Alignment.centerLeft, rollIn: true),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Two lines are always kept, so the gauge below never shifts under a finger.
          SizedBox(
            height: 2.6 * MediaQuery.textScalerOf(context).scale(Txt.small),
            child: Text(p.isOld(DateTime.now()) ? '$note This price may be outdated.' : note, maxLines: 2, style: type(Txt.small, color: ink.soft)),
          ),
        ],
      ),
    );
  }
}

class _Budgets extends StatelessWidget {
  const _Budgets({required this.settings, required this.onPick, required this.onOther});
  final Settings settings;
  final ValueChanged<int?> onPick;
  final VoidCallback onOther;

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context), now = settings.budget;
    final amounts = settings.motorcycle ? const [50, 100, 200, 500] : const [200, 500, 1000, 2000];
    Widget chip(String label, bool on, VoidCallback tap) => Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            tap();
          },
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedDefaultTextStyle(
                  duration: Move.of(context, const Duration(milliseconds: 220)),
                  style: type(Txt.body, weight: Txt.strong, color: on ? ink.onButton : ink.text),
                  child: Text(label),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final own = now != null && !amounts.contains(now), count = amounts.length + 2;
    final at = now == null ? 0 : own ? count - 1 : amounts.indexOf(now) + 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Material(
        color: ink.mist,
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            // One highlight that slides along the amounts.
            Positioned.fill(
              child: AnimatedAlign(
                duration: Move.of(context, Move.change),
                curve: Move.settle,
                alignment: Alignment(-1 + 2 * at / (count - 1), 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / count,
                  heightFactor: 1,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: DecoratedBox(decoration: BoxDecoration(color: ink.button, borderRadius: BorderRadius.circular(8))),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                chip('Full', now == null, () => onPick(null)),
                for (final a in amounts) chip('₱${pesos(a.toDouble())}', now == a, () => onPick(a)),
                chip(own ? '₱${pesos(now.toDouble())}' : 'Other', own, onOther),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A tank you set by dragging the level to match your own gauge.
class TankGauge extends StatefulWidget {
  const TankGauge({super.key, required this.tank, required this.left, required this.after, required this.onChanged});
  final double tank, left;

  /// How full it would be after buying, from 0 to 1.
  final double after;
  final ValueChanged<double> onChanged;

  @override
  State<TankGauge> createState() => _TankGaugeState();
}

class _TankGaugeState extends State<TankGauge> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _drawn = ValueNotifier(0);
  var _surface = Slosh();
  StreamSubscription<double>? _leaning;

  /// What is shown now, on its way to what the widget says.
  double _level = 0, _after = 0;
  double _slope = 0, _lean = 0, _pour = 0, _bubble = 0;
  Duration _since = Duration.zero;
  double _t = 0, _speed = 0;
  bool _holding = false;
  bool? _still;

  double get _goal => widget.left / widget.tank;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = Move.still(context);
    if (still == _still) return;
    _still = still;
    if (still) {
      // Also when the phone starts saving battery while the page is open.
      _leaning?.cancel();
      _leaning = null;
      _ticker.stop();
      _level = _goal;
      _after = widget.after;
      _slope = _lean = _pour = _bubble = 0;
      _surface = Slosh();
      return;
    }
    // Empty when the page opens, then the tank fills to where it is.
    _leaning = Lean.stream?.listen((v) {
      if ((v - _lean).abs() < .012) return;
      _surface.tip((_lean - v) * 90);
      _lean = v;
      _run();
    });
    _run();
  }

  @override
  void didUpdateWidget(TankGauge old) {
    super.didUpdateWidget(old);
    if (Move.still(context)) {
      _level = _goal;
      _after = widget.after;
      _drawn.value++;
      return;
    }
    if (_holding) {
      _level = _goal;
      _after = math.max(_after, _level);
    }
    _run();
  }

  void _run() {
    if (_ticker.isActive) return;
    _since = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration now) {
    final dt = math.min((now - _since).inMicroseconds / 1e6, .05);
    _since = now;
    _t += dt;
    double toward(double from, double to, double pace) {
      final v = to + (from - to) * math.exp(-dt * pace);
      return (to - v).abs() < .0008 ? to : v;
    }

    _level = toward(_level, _goal, 9);
    // More fuel is poured in; less is simply let out.
    final rising = widget.after - _after > .004 && !_holding;
    _after = toward(_after, widget.after, rising ? 3.4 : 10);
    _pour = toward(_pour, rising ? 1 : 0, rising ? 16 : 11);
    _slope = toward(_slope, _lean, 7);
    if (_pour > .3) {
      _surface.push(.27 + .02 * math.sin(_t * 23), 26 + 95 * math.sin(_t * 19), width: .05);
      _bubble = 1;
    }
    _bubble = toward(_bubble, _pour > .3 ? 1 : 0, 1.6);
    final moving = _surface.run(dt);
    _drawn.value++;
    if (!moving && _level == _goal && _after == widget.after && _slope == _lean && _pour < .01 && _bubble < .02) {
      _pour = _bubble = 0;
      _ticker.stop();
    }
  }

  void _set(double y, double height) {
    final step = widget.tank > 15 ? .5 : .1;
    final v = ((1 - y / height).clamp(0.0, 1.0) * widget.tank / step).round() * step;
    if ((v - widget.left).abs() > .01) {
      HapticFeedback.selectionClick();
      widget.onChanged(math.min(v, widget.tank));
    }
  }

  void _letGo() {
    _holding = false;
    if (Move.still(context)) return;
    _surface.tip(math.min(260, 60 + _speed * 14));
    _speed = 0;
    _run();
  }

  @override
  void dispose() {
    _leaning?.cancel();
    _ticker.dispose();
    _drawn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context), room = widget.tank - widget.left, step = widget.tank > 15 ? 1.0 : .1;
    const shape = BorderRadius.vertical(top: Radius.circular(12), bottom: Radius.circular(32));
    return LayoutBuilder(
      builder: (context, box) {
        final h = box.maxHeight;
        return Semantics(
          slider: true,
          label: 'Gas left in tank',
          value: '${liters(widget.left)} of ${liters(widget.tank)}',
          increasedValue: liters(math.min(widget.tank, widget.left + step)),
          decreasedValue: liters(math.max(0, widget.left - step)),
          onIncrease: () => widget.onChanged(math.min(widget.tank, widget.left + step)),
          onDecrease: () => widget.onChanged(math.max(0, widget.left - step)),
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragDown: (d) {
              _holding = true;
              _set(d.localPosition.dy, h);
            },
            onVerticalDragUpdate: (d) {
              _speed = _speed * .6 + d.delta.dy.abs();
              if (!Move.still(context)) {
                // The liquid is dragged along by the finger.
                _surface.push(d.localPosition.dx / box.maxWidth, d.delta.dy * 9, width: .14);
                _run();
              }
              _set(d.localPosition.dy, h);
            },
            onVerticalDragEnd: (_) => _letGo(),
            onVerticalDragCancel: _letGo,
            child: Container(
              foregroundDecoration: BoxDecoration(border: Border.all(color: ink.text, width: 3), borderRadius: shape),
              decoration: BoxDecoration(color: ink.mist, borderRadius: shape),
              clipBehavior: Clip.antiAlias,
              child: RepaintBoundary(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _GaugePainter(
                    this,
                    ink: ink,
                    left: liters(widget.left),
                    buying: widget.after >= .999 ? '${liters(room)} to fill up' : '${liters((widget.after * widget.tank - widget.left).clamp(0, widget.tank))} to buy',
                    scaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.g, {required this.ink, required this.left, required this.buying, required this.scaler}) : super(repaint: g._drawn);
  final _TankGaugeState g;
  final Tint ink;
  final String left, buying;
  final TextScaler scaler;

  TextPainter _text(String s, double size, double weight, Color c) => TextPainter(
    text: TextSpan(text: s, style: type(size, weight: weight, color: c, height: 1.1)),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final level = g._level, after = math.max(g._after, level), w = size.width, h = size.height;
    final y = h * (1 - level), top = h * (1 - after);
    final liquid = ink.dark ? const Color(0xFF9FBFC3) : Tint.petrolUp, onLiquid = ink.dark ? Tint.petrol : Colors.white;
    final fresh = liquid.withValues(alpha: .28), room = after > level + .001;
    // A full or empty tank has no surface to swing.
    double loose(double v) => (math.min(v, 1 - v) / .06).clamp(0, 1).toDouble();

    // What the money adds, lighter than what is already there.
    if (room) {
      final part = loose(after), added = after > .9985 ? (Path()..addRect(Offset.zero & size)) : g._surface.path(size, top, slope: g._slope * part, part: part);
      canvas.drawPath(added, Paint()..color = fresh);
    }

    final calm = loose(level) * (room ? .55 : 1), wave = g._surface.path(size, y, slope: g._slope * loose(level), part: calm);
    canvas.drawPath(wave, Paint()..color = liquid);
    void gleam() {
      if (level <= .01 || level >= .99) return;
      // The light that catches the edge of the surface.
      canvas
        ..save()
        ..clipPath(wave)
        ..drawPath(wave.shift(const Offset(0, 1)), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = onLiquid.withValues(alpha: .22))
        ..restore();
    }

    if (g._pour > .02) {
      // Fuel coming in from the nozzle, down to the rising surface.
      final x = w * .27, wide = 13 * g._pour, end = top + g._surface.at(.27) + 4;
      final stream = Path()..moveTo(x - wide / 2, 0);
      for (var i = 0; i <= 10; i++) {
        final a = i / 10;
        stream.lineTo(x - wide / 2 * (1 - .3 * a) + 1.6 * math.sin(a * 9 - g._t * 26), end * a);
      }
      for (var i = 10; i >= 0; i--) {
        final a = i / 10;
        stream.lineTo(x + wide / 2 * (1 - .3 * a) + 1.6 * math.sin(a * 9 - g._t * 26 + .8), end * a);
      }
      canvas.drawPath(stream..close(), Paint()..color = Color.alphaBlend(liquid.withValues(alpha: .45), ink.mist));
    }
    if (g._bubble > .03) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = ink.canvas.withValues(alpha: .75 * math.min(1, g._bubble * 1.6));
      for (var i = 0; i < 14; i++) {
        final seed = (i * .618) % 1, life = (g._t * (.55 + .5 * seed) + seed) % 1, deep = 24 + 110 * (1 - seed);
        final at = Offset(w * (.27 + (seed - .5) * .3 + .012 * math.sin(g._t * 5 + i)), top + 8 + deep * (1 - life));
        if (at.dy < h - 8) canvas.drawCircle(at, (1.6 + 3.4 * seed) * math.min(1, (1 - life) * 4), paint);
      }
    }

    void marks(Color c) {
      final line = Paint()
        ..color = c
        ..strokeWidth = 2.5;
      for (final (t, f) in const [('Full', 0.0), ('3/4', .25), ('1/2', .5), ('1/4', .75), ('Empty', 1.0)]) {
        final p = _text(t, Txt.small, Txt.strong, c), at = h * f;
        final up = f == 0 ? 8.0 : f == 1 ? h - p.height - 12 : at - p.height - 4;
        p.paint(canvas, Offset(w - p.width - 16, up));
        if (f > 0 && f < 1) canvas.drawLine(Offset(w - 60, at), Offset(w, at), line);
      }
    }

    void words(Color c) {
      marks(c);
      final buy = _text(buying, Txt.lead, Txt.strong, c), have = _text('$left left', Txt.lead, Txt.strong, c);
      if (y > buy.height + 44) buy.paint(canvas, Offset(16, y - buy.height - 24));
      if (h - y > have.height + 48) have.paint(canvas, Offset(16, y + 24));
    }

    // Written twice, so a word half under the liquid can be read on both sides.
    words(ink.text);
    canvas
      ..save()
      ..clipPath(wave)
      ..drawPath(wave, Paint()..color = liquid);
    words(onLiquid);
    canvas.restore();
    gleam();

    final grip = Rect.fromCenter(center: Offset(w / 2, y.clamp(22, h - 22)), width: 64, height: 40);
    final knob = RRect.fromRectAndRadius(grip, const Radius.circular(8));
    canvas
      ..drawRRect(knob, Paint()..color = ink.canvas)
      ..drawRRect(
        knob,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = ink.text,
      );
    final bar = Paint()
      ..color = ink.text
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (final d in const [-4.0, 4.0]) {
      canvas.drawLine(grip.center + Offset(-12, d), grip.center + Offset(12, d), bar);
    }
  }

  @override
  bool shouldRepaint(_GaugePainter o) => o.left != left || o.buying != buying || o.ink != ink || o.scaler != scaler;
}
