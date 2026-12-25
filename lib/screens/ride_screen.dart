import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import '../app_state.dart';
import '../data/prices.dart';
import '../data/saver.dart';
import '../data/stations.dart';
import '../ride/ride_control.dart';
import '../ride/ride_engine.dart';
import '../ui/directions.dart';
import '../ui/liquid.dart';
import '../ui/meter.dart';
import '../ui/motion.dart';
import '../ui/road.dart';
import '../ui/tint.dart';
import '../ui/parts.dart';
import '../ui/words.dart';

/// The riding screen in petrol, and in yellow once the station is close.
class _Skin {
  const _Skin({required this.back, required this.text, required this.soft, required this.number, required this.key, required this.onKey, required this.chip, required this.road});
  final Color back, text, soft, number, key, onKey, chip;
  final RoadLook road;

  static const petrol = _Skin(
    back: Tint.petrol,
    text: Colors.white,
    soft: Tint.petrolSoft,
    number: Tint.cheap,
    key: Colors.white,
    onKey: Tint.petrol,
    chip: Tint.petrolUp,
    road: RoadLook.petrol,
  );
  static const yellow = _Skin(
    back: Tint.cheap,
    text: Tint.petrol,
    soft: Tint.petrol,
    number: Tint.petrol,
    key: Tint.petrol,
    onKey: Colors.white,
    chip: Color(0xFFF2BC00),
    road: RoadLook.yellow,
  );
}

/// For a phone on the handlebar: one number, one place, one button.
class RideScreen extends StatefulWidget {
  const RideScreen({super.key});

  @override
  State<RideScreen> createState() => _RideScreenState();
}

class _RideScreenState extends State<RideScreen> with TickerProviderStateMixin {
  bool _starting = false;

  /// Meters of road gone by. It only moves when the rider does.
  late final _road = AnimationController.unbounded(vsync: this);

  /// How far the screen has filled with yellow.
  late final _flood = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100), reverseDuration: const Duration(milliseconds: 700));

  /// The little scene that shows what an alert is.
  late final _show = AnimationController(vsync: this, duration: const Duration(milliseconds: 3400));
  Spot? _last;
  DateTime _when = DateTime.now();
  bool _close = false, _wasOn = ride.on;

  @override
  void initState() {
    super.initState();
    ride.addListener(_heard);
    clearToast(context);
    _flood.addStatusListener((_) => mounted ? setState(() {}) : null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!ride.on) return _play();
      _heard();
      _drive(70, const Duration(milliseconds: 1500));
    });
  }

  @override
  void dispose() {
    ride.removeListener(_heard);
    _road.dispose();
    _flood.dispose();
    _show.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final me = AppScope.of(context).me, last = _last;
    if (me == null || me == last) return;
    final now = DateTime.now(), gone = now.difference(_when);
    _last = me;
    _when = now;
    if (last == null || !ride.on) return;
    final m = last.to(me);
    // The road runs at the speed the last stretch was ridden.
    if (m < 600) _drive(m, Duration(milliseconds: gone.inMilliseconds.clamp(900, 5000)), curve: Curves.linear);
  }

  void _drive(double meters, Duration time, {Curve curve = Curves.easeOutCubic}) {
    if (!Move.still(context)) _road.animateTo(_road.value + meters, duration: time, curve: curve);
  }

  void _play() {
    if (Move.still(context)) {
      _show.value = 1;
      return;
    }
    _show.forward(from: 0);
    _drive(110, _show.duration!, curve: Curves.easeInOutSine);
  }

  void _heard() {
    if (!mounted) return;
    if (ride.on && !_wasOn) _drive(160, const Duration(milliseconds: 2200)); // off we go
    _wasOn = ride.on;
    final s = ride.status, reach = AppScope.read(context).settings.alertMeters;
    // A little slack on the way out, so a wavering GPS does not make it flicker.
    final close = ride.on && s?.stationId != null && s!.meters <= reach * (_close ? 1.2 : 1);
    if (close == _close) return;
    setState(() => _close = close);
    if (Move.still(context)) {
      _flood.value = close ? 1 : 0;
    } else {
      close ? _flood.forward() : _flood.reverse();
    }
  }

  Future<void> _start() async {
    HapticFeedback.mediumImpact();
    setState(() => _starting = true);
    final r = await ride.start();
    if (!mounted) return;
    setState(() => _starting = false);
    AppScope.read(context).locate();
    if (r == RideStart.noLocation) toast(context, 'Alerts need your location. Turn it on in your phone’s settings.');
    if (r == RideStart.failed) toast(context, 'Alerts could not start. Try again.');
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: _close ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: Tint.petrol,
      body: ListenableBuilder(
        listenable: ride,
        builder: (context, _) => ride.on
            // Both pages are the same but for their colours. The yellow one is cut
            // to a rising wave, so each word changes just as it is reached.
            ? Stack(
                fit: StackFit.expand,
                children: [
                  if (!_flood.isCompleted) ExcludeSemantics(excluding: _close, child: _riding(context, _Skin.petrol)),
                  if (!_flood.isDismissed)
                    ClipPath(
                      clipper: UnderWave(_flood.drive(CurveTween(curve: Curves.easeInOutCubic))),
                      child: ExcludeSemantics(excluding: !_close, child: _riding(context, _Skin.yellow)),
                    ),
                ],
              )
            : SafeArea(child: _before(context)),
      ),
    ),
  );

  Widget _back(BuildContext context, Color color) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Align(alignment: Alignment.centerLeft, child: TextLink('Back', color: color, onTap: () => Navigator.pop(context))),
  );

  Widget _before(BuildContext context) {
    final app = AppScope.of(context), best = cheapestOf(app.nearby, DateTime.now());
    final reach = app.settings.alertMeters, short = MediaQuery.sizeOf(context).height < 700;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _back(context, Colors.white),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              SizedBox(
                height: short ? 160 : 250,
                child: AnimatedBuilder(
                  animation: _show,
                  builder: (context, _) {
                    // Ride up from two kilometers, and ring at the chosen distance.
                    final t = _show.value, far = t < .62;
                    return RoadScene(
                      travel: _road,
                      meters: far ? math.max(reach + 1400.0, 2000) : reach * .62,
                      price: best?.price.price.toStringAsFixed(2),
                      fade: Tint.petrol,
                      ringing: Move.still(context) ? 0 : ((t - .72) / .28).clamp(0, 1),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Arrive(
                      order: 1,
                      wait: 100,
                      child: Text('Get told when cheap gas is close', style: type(Txt.title, weight: Txt.strong, color: Colors.white, height: 1.08)),
                    ),
                    const SizedBox(height: 16),
                    Arrive(
                      order: 2,
                      wait: 100,
                      child: Text(
                        'Turn this on before a trip. Your phone sounds and vibrates as you get near the cheapest station, even while you use another app or the screen is off.',
                        style: type(Txt.body, color: Colors.white, height: 1.4),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Arrive(
                      order: 3,
                      wait: 100,
                      child: Text(
                        'Karga uses your location in the background only until you tap Stop. Where exactly you are stays on your phone.',
                        style: type(Txt.body, color: Tint.petrolSoft, height: 1.4),
                      ),
                    ),
                    ValueListenableBuilder(
                      valueListenable: saver,
                      builder: (context, saving, _) => !saving
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: Text(
                                'To save battery, Karga checks where you are less often until you get near the station.',
                                style: type(Txt.body, weight: Txt.strong, color: Colors.white, height: 1.4),
                              ),
                            ),
                    ),
                    const SizedBox(height: 24),
                    Arrive(order: 4, wait: 100, child: _AlertDistance(onPicked: _play)),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: BigButton('Turn on alerts', color: Colors.white, onColor: Tint.petrol, busy: _starting, onTap: _start),
        ),
      ],
    );
  }

  Widget _riding(BuildContext context, _Skin skin) {
    final app = AppScope.of(context), s = ride.status, station = s?.stationId == null ? null : app.book[s!.stationId!];
    return ColoredBox(
      color: skin.back,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _back(context, skin.text),
                const SizedBox(width: 8),
                Expanded(child: _Saving(color: skin.soft)),
                const SizedBox(width: 16),
              ],
            ),
            Expanded(
              child: station == null
                  ? Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(top: 60, child: RoadScene(travel: _road, look: skin.road)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            s == null || !s.found
                                ? 'Finding your location'
                                : s.offline
                                ? 'No signal. Trying again.'
                                : 'No ${app.fuel.label} prices from this week near you yet',
                            style: type(Txt.title, weight: Txt.strong, color: skin.text, height: 1.15),
                          ),
                        ),
                      ],
                    )
                  : LayoutBuilder(builder: (context, box) => _cheapest(context, skin, s!, station, box.maxHeight)),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), child: _AlertDistance(skin: skin, onPicked: _heard)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(child: BigButton('Stop', outline: true, onColor: skin.text, onTap: ride.stop)),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: BigButton(
                      'Directions',
                      color: skin.key,
                      onColor: skin.onKey,
                      onTap: station == null
                          ? null
                          : () async {
                              final ok = await openDirections(station, motorcycle: app.settings.motorcycle);
                              if (!ok && context.mounted) toast(context, 'No maps app found on this phone.');
                            },
                    ),
                  ),
                ],
              ),
            ),
            if (Theme.of(context).platform == TargetPlatform.android)
              Center(
                child: TextLink(
                  'Alerts stop by themselves?',
                  color: skin.soft,
                  onTap: () => showModalBottomSheet<void>(context: context, showDragHandle: true, builder: (_) => const _BatteryHelp()),
                ),
              ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  Widget _cheapest(BuildContext context, _Skin skin, RideStatus s, Station station, double height) {
    final app = AppScope.of(context);
    // With large text on a small phone the words come first and the road goes.
    final tight = height / MediaQuery.textScalerOf(context).scale(1) < 250;
    const side = EdgeInsets.symmetric(horizontal: 16);
    final price = FittedBox(
      alignment: Alignment.centerLeft,
      child: Meter(s.price.toStringAsFixed(2), size: 210, weight: weightFor(s.drivers), color: skin.number, rollIn: skin == _Skin.petrol),
    );
    final page = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: side,
          child: Text('Cheapest ${app.fuel.label} near you', style: type(Txt.body, weight: Txt.strong, color: skin.soft)),
        ),
        const SizedBox(height: 8),
        if (tight)
          Expanded(child: Padding(padding: side, child: price))
        else
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height * .42),
            child: Padding(padding: side, child: price),
          ),
        const SizedBox(height: 8),
        Padding(
          padding: side,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                station.title,
                maxLines: tight ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: type(Txt.lead, weight: Txt.strong, color: skin.text, height: 1.2),
              ),
              Text(
                app.source.isSample ? '${drivers(s.drivers)}. Sample price, not real' : '${drivers(s.drivers)} reported this',
                style: type(Txt.body, color: skin.soft),
              ),
            ],
          ),
        ),
        if (tight)
          Padding(padding: side, child: _Gap(s.meters, color: skin.text))
        else
          Expanded(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: RoadScene(travel: _road, meters: s.meters, price: s.price.toStringAsFixed(2), look: skin.road),
                ),
                Positioned(left: 16, bottom: 8, child: _Gap(s.meters, color: skin.text)),
              ],
            ),
          ),
      ],
    );
    // This text is already large, so it grows a little less than the rest.
    return tight ? MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: page) : page;
  }
}

/// Says so while the phone is saving battery.
class _Saving extends StatelessWidget {
  const _Saving({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: saver,
    builder: (context, saving, _) => !saving
        ? const SizedBox.shrink()
        : Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Icon(Icons.battery_saver, size: 20, color: color),
              const SizedBox(width: 4),
              Flexible(child: Text('Saving battery', maxLines: 1, overflow: TextOverflow.ellipsis, style: type(Txt.small, color: color))),
            ],
          ),
  );
}

/// The distance left, counting down smoothly between two positions.
class _Gap extends StatelessWidget {
  const _Gap(this.meters, {required this.color});
  final double meters;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: meters),
    duration: Move.of(context, const Duration(milliseconds: 1200)),
    curve: Curves.easeOut,
    builder: (context, m, _) => Text(distance(m), style: type(Txt.huge, weight: Txt.strong, color: color, height: 1.05)),
  );
}

class _AlertDistance extends StatelessWidget {
  const _AlertDistance({this.skin = _Skin.petrol, this.onPicked});
  final _Skin skin;
  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Row(
      children: [
        Expanded(child: Text('Alert me within', style: type(Txt.body, weight: Txt.strong, color: skin.text))),
        for (final m in const [300, 500, 1000])
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Semantics(
              button: true,
              selected: app.settings.alertMeters == m,
              child: Press(
                depth: .92,
                child: AnimatedContainer(
                  duration: Move.of(context, const Duration(milliseconds: 240)),
                  decoration: BoxDecoration(color: app.settings.alertMeters == m ? skin.key : skin.chip, borderRadius: BorderRadius.circular(8)),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        app.settings.alertMeters = m;
                        app.changed();
                        ride.reload();
                        onPicked?.call();
                      },
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 52, minWidth: 60),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          m == 1000 ? '1 km' : '$m m',
                          style: type(Txt.small, weight: Txt.strong, color: app.settings.alertMeters == m ? skin.onKey : skin.text),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _BatteryHelp extends StatelessWidget {
  const _BatteryHelp();

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Let Karga keep running', style: type(Txt.lead, weight: Txt.strong, color: ink.text)),
            const SizedBox(height: 8),
            Text(
              'Some phones close apps to save battery, often Xiaomi, OPPO, vivo and realme. In battery settings, find Karga and allow it to run without limits.',
              style: type(Txt.body, color: ink.text, height: 1.4),
            ),
            const SizedBox(height: 16),
            BigButton('Open battery settings', onTap: FlutterForegroundTask.openIgnoreBatteryOptimizationSettings),
          ],
        ),
      ),
    );
  }
}
