import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'package:maplibre_gl/maplibre_gl.dart';

import '../app_state.dart';
import '../data/prices.dart';
import '../data/stations.dart';
import '../ride/ride_control.dart';
import '../ui/glide.dart';
import '../ui/map_style.dart';
import '../ui/motion.dart';
import '../ui/tint.dart';
import '../ui/parts.dart';
import '../ui/price_text.dart';
import '../ui/sign_painter.dart';
import '../ui/words.dart';
import 'log_screen.dart';
import 'ride_screen.dart';
import 'settings_screen.dart';
import 'station_screen.dart';
import 'tank_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  /// How far the prices are pulled up over the map, from 0 to 1.
  final _lift = ValueNotifier(0.0);

  /// How far the prices are pushed down off the map, from 0 to 1.
  late final _full = AnimationController(vsync: this);
  bool _wide = false;

  /// Shows the whole map, or brings the prices back.
  void _showMap(bool wide) {
    if (_wide != wide) {
      HapticFeedback.selectionClick();
      setState(() => _wide = wide);
    }
    _full.animateTo(wide ? 1 : 0, duration: Move.of(context, Move.change), curve: Move.settle);
  }

  /// Lets the top of the price sheet be pulled down off the map.
  Widget _grip(double travel, Widget child) => RawGestureDetector(
    gestures: {
      _DownDrag: GestureRecognizerFactoryWithHandlers<_DownDrag>(
        () => _DownDrag(() => _lift.value == 0),
        (drag) => drag
          ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context) // the same start as the list, or the list wins
          ..onUpdate = ((d) => _full.value += d.primaryDelta! / travel)
          ..onEnd = ((d) => _showMap(d.primaryVelocity! > 300 || (d.primaryVelocity! > -300 && _full.value > .3)))
          ..onCancel = (() => _full.value > 0 ? _showMap(_wide) : null),
      ),
    },
    child: child,
  );

  @override
  void dispose() {
    _full.dispose();
    _lift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), ink = Tint.of(context), offers = app.nearby;
    final best = cheapestOf(offers, DateTime.now()), top = MediaQuery.paddingOf(context).top;
    // Small phones and large text get a smaller map, so prices are always in view.
    final tight = MediaQuery.sizeOf(context).height / MediaQuery.textScalerOf(context).scale(1) < 640;
    final foot = MediaQuery.paddingOf(context).bottom;
    final page = Scaffold(
      backgroundColor: ink.canvas,
      extendBody: true, // the map runs on behind the prices and the buttons
      body: LayoutBuilder(
        builder: (context, box) {
          final bar = MediaQuery.paddingOf(context).bottom, h = box.maxHeight - bar;
          final rest = tight ? .68 : .53, most = math.max(rest, (h - top - 72) / h), travel = h * rest + bar + 28;
          return Stack(
            children: [
              Positioned.fill(
                child: _MapPane(ink: ink, lift: _lift, full: _full, wide: _wide, cover: h * rest + bar, foot: foot, onWide: () => _showMap(true)),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: h,
                child: AnimatedBuilder(
                  animation: _full,
                  builder: (context, child) => Transform.translate(offset: Offset(0, _full.value * travel), child: child),
                  child: RepaintBoundary(
                    child: ExcludeSemantics(
                      excluding: _wide,
                      child: NotificationListener<DraggableScrollableNotification>(
                        onNotification: (n) {
                          _lift.value = most > rest ? ((n.extent - rest) / (most - rest)).clamp(0, 1) : 0;
                          return false;
                        },
                        child: DraggableScrollableSheet(
                          initialChildSize: rest,
                          minChildSize: rest,
                          maxChildSize: most,
                          snap: true,
                          snapAnimationDuration: Duration(milliseconds: Move.still(context) ? 1 : 260), // zero is not allowed
                          builder: (context, scroll) => DecoratedBox(
                            decoration: BoxDecoration(
                              color: ink.canvas,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                              boxShadow: const [
                                BoxShadow(color: Color(0x2600262D), blurRadius: 24, offset: Offset(0, -6)),
                                BoxShadow(color: Color(0x1F00262D), blurRadius: 3, offset: Offset(0, -1)),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                              child: _OfferList(offers: offers, best: best, scroll: scroll, grip: (child) => _grip(travel, child)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: top + 8,
                left: 12,
                right: 12,
                child: DecoratedBox(
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), boxShadow: _floating),
                  child: Material(
                    color: ink.canvas,
                    clipBehavior: Clip.antiAlias,
                    borderRadius: BorderRadius.circular(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: FuelBar(
                            fuel: app.fuel,
                            onPick: (f) {
                              app.setFuel(f);
                              ride.reload();
                            },
                          ),
                        ),
                        Container(width: 1, height: 28, color: ink.rule),
                        Semantics(
                          button: true,
                          label: 'Settings',
                          child: Builder(
                            builder: (context) => InkWell(
                              onTap: () => Navigator.push(context, GrowRoute<void>(builder: (_) => const SettingsScreen(), from: placeOf(context))),
                              child: SizedBox.square(dimension: 52, child: Icon(Icons.settings, size: 25, color: ink.text)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // The way back, level with the location button.
              Positioned(
                left: 12,
                right: 12 + 52 + 8,
                bottom: foot + 16,
                child: AnimatedBuilder(
                  animation: _full,
                  builder: (context, child) => Visibility(
                    visible: _full.value > 0,
                    child: Transform.translate(offset: Offset(0, (1 - _full.value) * (foot + 96)), child: child),
                  ),
                  child: GestureDetector(
                    onVerticalDragEnd: (d) => d.primaryVelocity! < -100 ? _showMap(false) : null,
                    child: DecoratedBox(
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), boxShadow: _floating),
                      child: BigButton('Show prices', onTap: () => _showMap(false)),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
      // In the Scaffold's own place for it, so messages sit above these buttons.
      bottomNavigationBar: AnimatedBuilder(
        animation: _full,
        builder: (context, child) => FractionalTranslation(translation: Offset(0, _full.value * 1.05), child: child),
        child: ExcludeSemantics(
          excluding: _wide,
          child: Container(
            decoration: BoxDecoration(color: ink.canvas, border: Border(top: BorderSide(color: ink.rule))),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: SafeArea(
              top: false,
              child: ListenableBuilder(
                listenable: ride,
                builder: (context, _) => Row(
                  children: [
                    // Handy for some, but logging prices is what the app lives on.
                    Expanded(
                      flex: 2,
                      child: Builder(
                        builder: (context) => BigButton(
                          ride.on ? 'Alerts on' : 'Alerts',
                          outline: true,
                          onTap: () => Navigator.push(
                            context,
                            GrowRoute<void>(builder: (_) => const RideScreen(), from: placeOf(context), fromColor: ink.canvas, color: Tint.petrol),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: Builder(builder: (context) => BigButton('Log a price', onTap: () => openLog(context))),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return PopScope(
      canPop: !_wide,
      onPopInvokedWithResult: (popped, _) => popped ? null : _showMap(false),
      child: page,
    );
  }
}

/// Follows the finger only when it goes down, so pulling up still moves the list.
class _DownDrag extends VerticalDragGestureRecognizer {
  _DownDrag(this.free);
  final bool Function() free;

  @override
  bool isPointerAllowed(PointerEvent event) => free() && super.isPointerAllowed(event);

  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) =>
      globalDistanceMoved > computeHitSlop(pointerDeviceKind, gestureSettings);
}

const _floating = [
  BoxShadow(color: Color(0x2600262D), blurRadius: 14, offset: Offset(0, 4)),
  BoxShadow(color: Color(0x2400262D), blurRadius: 2, offset: Offset(0, 1)),
];

/// Starts a report at the nearest station.
void openLog(BuildContext context) {
  final app = AppScope.read(context), near = app.book.near(app.me ?? app.center, 5000);
  if (near.isEmpty) return toast(context, 'No gas station within 5 km. Move the map to one and tap it.');
  Navigator.push(
    context,
    GrowRoute<void>(
      builder: (_) => LogScreen(station: near.first, fuel: app.fuel),
      from: placeOf(context),
      fromColor: Tint.of(context).button,
      color: Tint.of(context).canvas,
    ),
  );
}

class _TankStrip extends StatelessWidget {
  const _TankStrip({required this.best});
  final Offer? best;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), ink = Tint.of(context), s = app.settings, room = s.tank - s.left;
    return Semantics(
      container: true, // its own button for screen readers, apart from the headings below
      button: true,
      child: Material(
        color: ink.mist,
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            GrowRoute<void>(builder: (_) => TankScreen(offer: best), from: placeOf(context), fromColor: ink.mist, color: ink.canvas),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: ink.rule))),
            child: Row(
              children: [
                _MiniTank(level: s.left / s.tank),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${liters(s.left)} left of ${liters(s.tank)}', style: type(Txt.body, weight: Txt.strong, color: ink.text)),
                      Text(
                        room < .05
                            ? 'It is full'
                            : s.budget == null
                            ? '${liters(room)} to fill it up'
                            : 'Buying ₱${pesos(s.budget!.toDouble())} of gas',
                        style: type(Txt.small, color: ink.soft),
                      ),
                    ],
                  ),
                ),
                Text('Edit', style: type(Txt.body, weight: Txt.strong, color: ink.text, decoration: TextDecoration.underline)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The tank in small. Its level swings a little whenever it changes.
class _MiniTank extends StatelessWidget {
  const _MiniTank({required this.level});
  final double level;

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context);
    const shape = BorderRadius.vertical(top: Radius.circular(4), bottom: Radius.circular(8));
    return Container(
      width: 28,
      height: 40,
      foregroundDecoration: BoxDecoration(border: Border.all(color: ink.text, width: 2.5), borderRadius: shape),
      decoration: BoxDecoration(color: ink.canvas, borderRadius: shape),
      clipBehavior: Clip.antiAlias,
      child: TweenAnimationBuilder<double>(
        key: ValueKey(level),
        tween: Tween(begin: 1, end: 0),
        duration: Move.of(context, const Duration(milliseconds: 1500)),
        builder: (context, v, _) => CustomPaint(painter: _MiniTankPainter(level.clamp(0, 1), v, ink.dark ? ink.soft : Tint.petrolUp)),
      ),
    );
  }
}

class _MiniTankPainter extends CustomPainter {
  _MiniTankPainter(this.level, this.left, this.color);
  final double level, left;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height * (1 - level), lean = 9 * left * left * math.sin(left * 15);
    canvas.drawPath(
      Path()..addPolygon([Offset(0, y + lean), Offset(size.width, y - lean), size.bottomRight(Offset.zero), size.bottomLeft(Offset.zero)], true),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_MiniTankPainter o) => o.left != left || o.level != level || o.color != color;
}

class _OfferList extends StatefulWidget {
  const _OfferList({required this.offers, required this.best, required this.scroll, required this.grip});
  final List<Offer> offers;
  final Offer? best;
  final ScrollController scroll;
  final Widget Function(Widget) grip;

  @override
  State<_OfferList> createState() => _OfferListState();
}

class _OfferListState extends State<_OfferList> {
  /// Counts each new order of the list, so rows glide then and only then.
  int _turn = 0;
  DateTime _since = DateTime.now();
  Fuel? _fuel;
  List<Offer> get offers => widget.offers;
  Offer? get best => widget.best;

  @override
  void didUpdateWidget(_OfferList old) {
    super.didUpdateWidget(old);
    final was = old.offers, now = widget.offers;
    var same = was.length == now.length;
    for (var i = 0; same && i < now.length; i++) {
      same = was[i].station == now[i].station;
    }
    if (same) return;
    _turn++;
    _since = DateTime.now();
  }

  @override
  Widget build(BuildContext context) {
    // Rows built right after a change arrive; rows scrolled into view are just there.
    final arriving = DateTime.now().difference(_since) < const Duration(milliseconds: 250);
    final app = AppScope.of(context), ink = Tint.of(context), now = DateTime.now(), s = app.settings;
    final hasRoom = s.tank - s.left >= .05;
    final gets = !hasRoom ? '' : s.budget == null ? 'Full tank' : '₱${pesos(s.budget!.toDouble())} gets';
    if (_fuel != app.fuel) {
      _fuel = app.fuel;
      _turn++;
    }
    final places = {for (final (i, o) in offers.indexed) o.station.id: i + 1};
    return RefreshIndicator(
      onRefresh: app.refresh,
      color: ink.onButton,
      backgroundColor: ink.button,
      child: ListView.builder(
        controller: widget.scroll,
        padding: const EdgeInsets.only(bottom: 12),
        physics: const AlwaysScrollableScrollPhysics(),
        addRepaintBoundaries: false, // each row has its own, inside its Glide
        addAutomaticKeepAlives: false,
        findChildIndexCallback: (key) => key is ValueKey<String> ? places[key.value] : 0,
        itemCount: offers.length + 1 + (offers.isEmpty ? 1 : 0),
        itemBuilder: (context, i) {
          if (i == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                widget.grip(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ColoredBox(
                        color: ink.mist,
                        child: Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            margin: const EdgeInsets.only(top: 8),
                            decoration: BoxDecoration(color: ink.soft.withValues(alpha: .45), borderRadius: BorderRadius.circular(2)),
                          ),
                        ),
                      ),
                      _TankStrip(best: best),
                    ],
                  ),
                ),
                if (app.source.isSample) _Note('Sample prices, not real', ink),
                if (app.failed && offers.isNotEmpty) _Note('No signal. These prices may have changed.', ink),
                if (app.locationKnown && !app.locationAllowed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextLink('Turn on location to see what is near you', underline: true, onTap: () => app.locate(ask: true)),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      Expanded(child: Text('${app.fuel.label} per liter', style: type(Txt.body, weight: Txt.strong, color: ink.text))),
                      Text(offers.isEmpty ? '' : gets, style: type(Txt.small, weight: Txt.strong, color: ink.text)),
                    ],
                  ),
                ),
              ],
            );
          }
          if (offers.isEmpty && app.waiting) return const _Waiting();
          if (offers.isEmpty) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Text(
                app.failed
                    ? 'No signal, so ${app.fuel.label} prices could not load. Pull down to try again.'
                    : 'Nobody has logged ${app.fuel.label} here yet. Tap Log a price to be the first.',
                style: type(Txt.body, color: ink.soft),
              ),
            );
          }
          final o = offers[i - 1], row = _OfferRow(offer: o, cheapest: o.station == best?.station, now: now, order: i - 1, arriving: arriving);
          // Old prices come last. Say so once, where they begin.
          final first = o.price.isOld(now) && (i == 1 || !offers[i - 2].price.isOld(now));
          return Glide(
            key: ValueKey(o.station.id),
            turn: _turn,
            order: i - 1,
            arriving: arriving,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (first)
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                    decoration: BoxDecoration(color: ink.canvas, border: Border(top: BorderSide(color: ink.rule))),
                    child: Text('From before Tuesday’s price change', style: type(Txt.body, weight: Txt.strong, color: ink.text)),
                  ),
                row,
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Empty boards while prices are on their way.
class _Waiting extends StatefulWidget {
  const _Waiting();

  @override
  State<_Waiting> createState() => _WaitingState();
}

class _WaitingState extends State<_Waiting> with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Move.still(context) ? _run.stop() : _run.repeat();
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context);
    Widget bar(double w, double h, int row) => AnimatedBuilder(
      animation: _run,
      builder: (context, _) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: Color.lerp(ink.mist, ink.rule, .5 + .5 * math.sin((_run.value - row * .12) * 2 * math.pi)),
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
    return Semantics(
      label: 'Looking for prices near you.',
      child: Column(
        children: [
          for (var i = 0; i < 5; i++)
            Container(
              height: 80,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: ink.rule))),
              child: Row(
                children: [
                  bar(108, 48, i),
                  const SizedBox(width: 12),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [bar(120, 16, i), const SizedBox(height: 8), bar(80, 12, i)],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, this.ink);
  final String text;
  final Tint ink;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    child: Text(text, style: type(Txt.small, weight: Txt.strong, color: ink.warn)),
  );
}

class _OfferRow extends StatelessWidget {
  const _OfferRow({required this.offer, required this.cheapest, required this.now, required this.order, required this.arriving});
  final Offer offer;
  final bool cheapest, arriving;
  final DateTime now;
  final int order;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), ink = Tint.of(context), p = offer.price, s = app.settings;
    final buy = app.purchase(p), hasRoom = s.tank - s.left >= .05;
    final gets = !hasRoom ? null : s.budget == null ? '₱${pesos(buy.pesos)}' : buy.overflows ? 'Full, ₱${pesos(buy.pesos)}' : liters(buy.liters);
    // Large text needs the width, so cost and distance move under the name.
    final stack = MediaQuery.textScalerOf(context).scale(1) > 1.25;
    return Semantics(
      button: true,
      child: Material(
        color: ink.canvas, // rows pass over each other while they change places
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            GrowRoute<void>(
              builder: (_) => StationScreen(station: offer.station),
              from: placeOf(context),
              fromColor: cheapest ? Tint.cheap : ink.canvas,
              color: Tint.petrol,
            ),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 80),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: ink.rule))),
            child: Row(
              children: [
                SizedBox(
                  width: 108,
                  height: cheapest ? 72 : 52,
                  child: Sheen(
                    trigger: cheapest,
                    atStart: cheapest && arriving,
                    wait: const Duration(milliseconds: 900),
                    strength: cheapest ? .6 : 0,
                    child: AnimatedContainer(
                      duration: Move.of(context, Move.change),
                      curve: Move.settle,
                      decoration: BoxDecoration(color: cheapest ? Tint.cheap : Tint.cheap.withValues(alpha: 0), borderRadius: BorderRadius.circular(4)),
                      child: MediaQuery.withNoTextScaling(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (cheapest) Text('Cheapest', style: type(Txt.small, weight: Txt.strong, color: Tint.petrol, height: 1.25)),
                            PriceText(
                              p,
                              size: p.price < 100 ? 48 : 40, // five digits in the same box
                              color: cheapest ? Tint.petrol : ink.text,
                              fill: cheapest ? Tint.cheap : ink.canvas,
                              rollIn: arriving,
                              wait: Duration(milliseconds: order.clamp(0, 9) * 38),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(offer.station.brand, maxLines: 1, overflow: TextOverflow.ellipsis, style: type(Txt.body, weight: Txt.strong, color: ink.text)),
                      if (offer.station.place.isNotEmpty)
                        Text(offer.station.place, maxLines: 1, overflow: TextOverflow.ellipsis, style: type(Txt.small, color: ink.soft)),
                      Text('${drivers(p.drivers)}, ${day(p.at, now)}', style: type(Txt.small, color: ink.soft)),
                      if (stack) Text([?gets, distance(offer.meters)].join(', '), style: type(Txt.small, weight: Txt.strong, color: ink.text)),
                    ],
                  ),
                ),
                if (!stack) ...[
                  const SizedBox(width: 8),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (gets != null) Text(gets, style: type(Txt.body, weight: Txt.strong, color: ink.text)),
                      Text(distance(offer.meters), style: type(Txt.small, color: ink.soft)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MapPane extends StatefulWidget {
  const _MapPane({
    required this.ink,
    required this.lift,
    required this.full,
    required this.wide,
    required this.cover,
    required this.foot,
    required this.onWide,
  });
  final Tint ink;
  final ValueNotifier<double> lift;
  final Animation<double> full;

  /// The whole map is shown. Otherwise its lowest [cover] points are behind the prices.
  final bool wide;
  final double cover, foot;
  final VoidCallback onWide;

  @override
  State<_MapPane> createState() => _MapPaneState();
}

class _MapPaneState extends State<_MapPane> {
  MapLibreMapController? _map;
  bool _styled = false, _busy = false, _again = false;

  static const _near = 14.4, _tilt = 36.0; // steeper shows more far streets, and dragging starts to stutter
  bool _flown = false;

  /// The map stays with the rider until they move it themselves.
  bool _follow = true;
  Spot? _shown;
  final _drawn = <String>{};
  Fuel? _signsFuel;
  late AppState _app;
  bool? _still;

  @override
  void initState() {
    super.initState();
    _app = AppScope.read(context);
    _app.fix.addListener(_placeDot);
  }

  @override
  void dispose() {
    _app.fix.removeListener(_placeDot);
    super.dispose();
  }

  /// The blue dot. The map would ask for the position by itself, every second
  /// and also while the phone saves battery, so it is told instead.
  void _placeDot() {
    if (_app.fix.value case Position(:final latitude, :final longitude, :final accuracy)) {
      unawaited(_map?.updateManualLocation(ManualLocationUpdate(target: LatLng(latitude, longitude), horizontalAccuracy: accuracy)));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _app = AppScope.of(context);
    final still = Move.still(context), turned = _still != null && _still != still;
    _still = still;
    // The phone began or stopped saving battery: lay the map flat, or lean it back.
    if (turned) _refit(_edgesOf(widget), tilt: still ? 0 : _tilt);
    _keepUp();
    _drawSigns();
  }

  @override
  void didUpdateWidget(_MapPane old) {
    super.didUpdateWidget(old);
    if (old.ink != widget.ink) {
      _styled = false; // the new style loads without our signs
      _marked = null;
    }
    if (old.wide != widget.wide || old.cover != widget.cover) _refit(_edgesOf(old));
  }

  /// More or less of the map is open: what was in the middle goes to the new middle.
  void _refit(EdgeInsets old, {double? tilt}) {
    final map = _map, now = map?.cameraPosition;
    if (map == null || now == null) return;
    if (_follow && _app.me != null) return _aim(420);
    final lat = now.target.latitude, middle = Spot(lat + _south(now.zoom, lat, now.tilt, old) / 111320, now.target.longitude);
    _go(_look(middle, now.zoom, tilt ?? now.tilt), 420);
  }

  void _go(CameraPosition to, int milliseconds) {
    final view = CameraUpdate.newCameraPosition(to);
    Move.still(context) ? _map!.moveCamera(view) : _map!.animateCamera(view, duration: Duration(milliseconds: milliseconds));
  }

  void _keepUp() {
    final me = _app.me, map = _map;
    if (!_follow || me == null || map == null || (_shown != null && _shown!.to(me) < 60)) return;
    final far = _shown == null || _shown!.to(me) > 3000, first = _shown == null && !_flown;
    _shown = me;
    if (first && !Move.still(context)) {
      // Come down from above the city to the rider's own streets.
      _flown = true;
      map.moveCamera(CameraUpdate.newCameraPosition(_look(me, 12.6, 0)));
      _aim(2200);
    } else {
      _aim(far ? 1200 : 900);
    }
  }

  /// Points the map so that both the rider and the cheapest sign are in view.
  void _aim(int milliseconds) {
    final me = _app.me;
    if (me == null || _map == null) return;
    final tilt = Move.still(context) ? 0.0 : _tilt, best = cheapestOf(_app.nearby, DateTime.now())?.station.spot;
    if (best != null) {
      final middle = Spot((me.lat + best.lat) / 2, (me.lon + best.lon) / 2);
      for (var zoom = _near; zoom >= 12; zoom -= .1) {
        if (_fits(me, best, middle, zoom, tilt)) return _go(_look(middle, zoom, tilt), milliseconds);
      }
    }
    _go(_look(me, _near, tilt), milliseconds);
  }

  /// Whether the rider and the cheapest sign are both in the open part of the
  /// map, clear of the buttons, when it is centred on [middle].
  bool _fits(Spot me, Spot best, Spot middle, double zoom, double tilt) {
    final size = MediaQuery.sizeOf(context), edges = _edgesOf(widget), scale = _meters(zoom, middle.lat), south = _south(zoom, middle.lat, tilt, edges);
    Offset place(Spot s) {
      final east = (s.lon - middle.lon) * 111320 * math.cos(middle.lat * math.pi / 180) / scale;
      final north = ((s.lat - middle.lat) * 111320 + south) / scale, a = tilt * math.pi / 180, eye = 1.5 * size.height;
      final near = eye / (eye + north * math.sin(a));
      return Offset(size.width / 2 + east * near, size.height / 2 - north * math.cos(a) * near);
    }

    final open = Rect.fromLTRB(16, edges.top + 8, size.width - 16, size.height - edges.bottom - 24), at = place(me), post = place(best);
    final sign = Rect.fromLTRB(post.dx - 42, post.dy - 58, post.dx + 42, post.dy);
    final keys = Rect.fromLTWH(size.width - 72, size.height - edges.bottom - 136, 72, 136);
    return open.contains(at) && open.contains(sign.topLeft) && open.contains(sign.bottomRight) && (widget.wide || !keys.overlaps(sign));
  }

  static double _meters(double zoom, double lat) => 78271.5 * math.cos(lat * math.pi / 180) / math.pow(2, zoom);

  /// What the fuel bar and the price sheet cover of the map.
  EdgeInsets _edgesOf(_MapPane w) =>
      EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 72, bottom: w.wide ? w.foot + 16 + 60 : w.cover);

  /// Meters from the middle of the open part down to the middle of the whole
  /// map, which is what the map is steered by. The map looks at the street from
  /// one and a half times its own height. (It can also be told its covered
  /// edges, but on Android it forgets them with every move.)
  double _south(double zoom, double lat, double tilt, EdgeInsets edges) {
    final eye = 1.5 * MediaQuery.sizeOf(context).height, up = (edges.bottom - edges.top) / 2, a = tilt * math.pi / 180;
    return up * eye / (eye * math.cos(a) - up * math.sin(a)) * _meters(zoom, lat);
  }

  /// The view with [at] in the middle of the open part of the map.
  CameraPosition _look(Spot at, double zoom, double tilt) =>
      CameraPosition(target: LatLng(at.lat - _south(zoom, at.lat, tilt, _edgesOf(widget)) / 111320, at.lon), zoom: zoom, tilt: tilt);

  /// Keeps [child] just above the prices, or above [low] once they are gone.
  Widget _above(double gap, double low, {double? left, double? right, required Widget child}) => Positioned(
    left: left,
    right: right,
    bottom: 0,
    child: AnimatedBuilder(
      animation: widget.full,
      builder: (context, child) =>
          Transform.translate(offset: Offset(0, -(widget.cover + gap + (widget.foot + low - widget.cover - gap) * widget.full.value)), child: child),
      child: child,
    ),
  );

  Widget _key(IconData icon, String label, VoidCallback onTap) => Semantics(
    button: true,
    label: label,
    child: Press(
      depth: .9,
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), boxShadow: _floating),
        child: Material(
          color: widget.ink.canvas,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: SizedBox.square(dimension: 52, child: Icon(icon, color: widget.ink.text, size: icon == Icons.fullscreen ? 30 : 25)),
          ),
        ),
      ),
    ),
  );

  void _goToMe() {
    HapticFeedback.selectionClick();
    _follow = true;
    _shown = null;
    if (_app.me == null) _app.locate(ask: true);
    _keepUp();
  }

  /// Cut into few, large tiles: each tile on screen is drawn on its own.
  Future<void> _source(String id, Map<String, Object> data) => _map!.addSource(id, GeojsonSourceProperties(data: data, maxzoom: 12));

  Future<void> _onStyle() async {
    final map = _map;
    if (map == null) return;
    _drawn.clear();
    // Every station is a small post. The ones with a price also get a sign.
    await _source('stations', {
      'type': 'FeatureCollection',
      'features': [for (final s in _app.book.all) _point(s, const {})],
    });
    String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    await map.addCircleLayer(
      'stations',
      'posts',
      CircleLayerProperties(
        circleColor: hex(widget.ink.text),
        circleStrokeColor: hex(widget.ink.canvas),
        circleStrokeWidth: 1.5,
        circleRadius: const ['interpolate', ['linear'], ['zoom'], 10, 1.2, 13, 3.2, 16, 6],
      ),
      minzoom: 10,
      enableInteraction: false,
    );
    await map.addGeoJsonSource('best', {'type': 'FeatureCollection', 'features': <Object>[]});
    await map.addCircleLayer('best', 'best', _ring(0, 0), enableInteraction: false);
    await _source('signs', {'type': 'FeatureCollection', 'features': <Object>[]});
    await map.addSymbolLayer(
      'signs',
      'signs',
      const SymbolLayerProperties(
        iconImage: ['get', 'sign'],
        iconAnchor: 'bottom',
        iconAllowOverlap: false,
        iconPadding: 1,
        symbolSortKey: ['get', 'rank'],
      ),
      minzoom: 11,
    );
    _styled = true;
    _drawSigns();
  }

  static CircleLayerProperties _ring(double radius, double alpha) => CircleLayerProperties(
    circleColor: '#FFCF24',
    circleRadius: radius,
    circleOpacity: alpha,
    circlePitchAlignment: 'map', // flat on the street
  );

  Station? _marked;
  int _ping = 0;

  /// Three rings on the street around the cheapest station, when it is a new one.
  Future<void> _mark(Station? best) async {
    final map = _map;
    if (map == null || best == _marked) return;
    _marked = best;
    if (_follow && _shown != null) _aim(1200);
    final ping = ++_ping;
    await map.setGeoJsonSource('best', {'type': 'FeatureCollection', 'features': [if (best != null) _point(best, const {})]});
    if (best == null || !mounted || Move.still(context)) return;
    for (var i = 0; i < 3 * 26; i++) {
      final t = i % 26 / 25;
      await map.setLayerProperties('best', _ring(6 + 58 * Curves.easeOut.transform(t), .75 * (1 - t)));
      await Future<void>.delayed(const Duration(milliseconds: 32));
      if (!mounted || !_styled || ping != _ping) return;
    }
  }

  static Map<String, Object> _point(Station s, Map<String, Object> properties) => {
    'type': 'Feature',
    'id': s.index,
    'properties': properties,
    'geometry': {'type': 'Point', 'coordinates': [s.spot.lon, s.spot.lat]},
  };

  /// Draws a sign for each priced station near the middle of the map. The
  /// cheapest goes first, so it is never the one hidden when signs overlap.
  Future<void> _drawSigns() async {
    final map = _map;
    if (!_styled || map == null) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    Future<void> show(List<Map<String, Object>> signs) => map.setGeoJsonSource('signs', {'type': 'FeatureCollection', 'features': signs});
    try {
      final fuel = _app.fuel, painter = SignPainter(widget.ink, MediaQuery.devicePixelRatioOf(context));
      bool current() => mounted && _styled && _app.fuel == fuel;
      // Never leave another fuel's prices up while the new signs are drawn.
      if (_signsFuel != fuel) await show(const []);
      _signsFuel = fuel;
      if (!current()) return;
      final now = DateTime.now(), best = cheapestOf(_app.nearby, now)?.station;
      final offers = offersNear(_app.book, _app.prices, fuel, _app.center, 9000, now)..sort((a, b) => a.meters.compareTo(b.meters));
      final signs = <({Offer offer, String name, bool old, bool cheap, int rank})>[];
      for (final (i, o) in offers.take(160).indexed) {
        final old = o.price.isOld(now), cheap = o.station == best;
        // Only four ranks: the map draws each rank on its own, every frame.
        final sign = (offer: o, name: painter.name(o.station.brand, o.price, old: old, cheap: cheap), old: old, cheap: cheap, rank: cheap ? 0 : old ? 3 : i < 24 ? 1 : 2);
        signs.insert(cheap ? 0 : signs.length, sign);
      }
      // The cheapest and the nearest few go up at once, the rest right behind.
      final up = <Map<String, Object>>[];
      for (final (from, to) in const [(0, 6), (6, 28), (28, 160)]) {
        final some = signs.skip(from).take(to - from).toList();
        if (some.isEmpty && from > 0) break;
        final fresh = {for (final s in some) if (!_drawn.contains(s.name)) s.name: s};
        await Future.wait([
          for (final s in fresh.values)
            painter.draw(s.offer.station.brand, s.offer.price, old: s.old, cheap: s.cheap).then((png) async {
              if (!current()) return;
              await map.addImage(s.name, png, false, painter.scale);
              _drawn.add(s.name);
            }),
        ]);
        if (!current()) return;
        up.addAll([for (final s in some) _point(s.offer.station, {'sign': s.name, 'rank': s.rank})]);
        await show(up);
        if (from == 0 && current()) unawaited(_mark(best));
      }
    } finally {
      _busy = false;
      if (_again && mounted) {
        _again = false;
        unawaited(_drawSigns());
      }
    }
  }

  void _open(Station s, math.Point<double> at) => Navigator.push(
    context,
    GrowRoute<void>(
      builder: (_) => StationScreen(station: s),
      from: Rect.fromCenter(center: Offset(at.x, at.y - 24), width: 72, height: 48),
      fromColor: widget.ink.sign,
      color: Tint.petrol,
    ),
  );

  /// Posts are small, so a tap takes the closest one within a fingertip.
  void _tapped(math.Point<double> point, LatLng at) {
    final zoom = _map?.cameraPosition?.zoom ?? 14;
    final metersPerPixel = 78271.5 * math.cos(at.latitude * math.pi / 180) / math.pow(2, zoom);
    final near = zoom < 11 ? const <Station>[] : _app.book.near(Spot(at.latitude, at.longitude), 26 * metersPerPixel);
    if (near.isNotEmpty) _open(near.first, point);
  }

  @override
  Widget build(BuildContext context) {
    final ink = widget.ink, top = MediaQuery.paddingOf(context).top, start = _app.me ?? _app.center;
    // Too little map for two buttons on top of each other.
    final short = MediaQuery.sizeOf(context).height - widget.cover - top - 72 < 52 * 2 + 8 + 16 + 12;
    return Stack(
      children: [
        Positioned.fill(
          child: Semantics(
            label: 'Map of gas stations. The list below has the same prices.',
            child: MapLibreMap(
              styleString: mapStyle(ink),
              initialCameraPosition: _look(start, 12.6, 0),
              trackCameraPosition: true,
              rotateGesturesEnabled: false,
              tiltGesturesEnabled: false,
              compassEnabled: false,
              attributionEnabled: false,
              foregroundLoadColor: ink.land,
              minMaxZoomPreference: const MinMaxZoomPreference(5, 18),
              myLocationEnabled: _app.locationAllowed,
              locationSource: const ManualLocationSource(),
              onMapCreated: (c) {
                _map = c;
                _placeDot();
                c.onFeatureTapped.add((at, _, id, _, _) {
                  final i = int.tryParse(id);
                  if (i != null && i < _app.book.all.length) _open(_app.book.all[i], at);
                });
              },
              onStyleLoadedCallback: () {
                _keepUp();
                _onStyle();
              },
              onCameraMoveStarted: (why) {
                if (why == CameraMoveReason.gesture) _follow = false;
              },
              onMapClick: _tapped,
              onCameraIdle: () {
                final now = _map?.cameraPosition;
                if (now == null) return;
                final lat = now.target.latitude, spot = Spot(lat + _south(now.zoom, lat, now.tilt, _edgesOf(widget)) / 111320, now.target.longitude);
                if (spot.to(_app.center) < 1500) return;
                _app.center = spot;
                _app.refresh(onlyIfStale: true);
                _drawSigns();
              },
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top + 14,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [ink.land, ink.land, ink.land.withValues(alpha: 0)],
                  stops: const [0, .6, 1],
                ),
              ),
            ),
          ),
        ),
        _above(
          6,
          16 + 60 + 8,
          left: 12,
          child: DecoratedBox(
            decoration: BoxDecoration(color: ink.land, borderRadius: BorderRadius.circular(4)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              child: MediaQuery.withNoTextScaling(child: Text('OpenFreeMap © OpenMapTiles, data © OpenStreetMap', style: type(12, color: ink.soft))),
            ),
          ),
        ),
        _above(
          short ? 25 : 16,
          20, // level with the taller Show prices
          right: 12,
          child: Flex(
            direction: short ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            children: [
              FadeTransition(
                opacity: ReverseAnimation(widget.full),
                child: IgnorePointer(
                  ignoring: widget.wide,
                  child: ExcludeSemantics(excluding: widget.wide, child: _key(Icons.fullscreen, 'Full map', widget.onWide)),
                ),
              ),
              const SizedBox.square(dimension: 8),
              _key(Icons.my_location, 'Go to my location', _goToMe),
            ],
          ),
        ),
        // The map steps back as the prices come up over it.
        Positioned.fill(
          child: IgnorePointer(
            child: ValueListenableBuilder(
              valueListenable: widget.lift,
              builder: (context, lift, _) => ColoredBox(color: ink.land.withValues(alpha: lift * .75)),
            ),
          ),
        ),
      ],
    );
  }
}
