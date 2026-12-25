import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../data/price_source.dart';
import '../data/prices.dart';
import '../data/stations.dart';
import '../ride/ride_control.dart';
import '../ui/directions.dart';
import '../ui/motion.dart';
import '../ui/tint.dart';
import '../ui/parts.dart';
import '../ui/price_text.dart';
import '../ui/words.dart';
import 'log_screen.dart';
import 'tank_screen.dart';

/// One station, drawn as its own roadside price board.
class StationScreen extends StatefulWidget {
  const StationScreen({super.key, required this.station, this.open, this.reported = false});
  final Station station;
  final Fuel? open;

  /// Straight after reporting [open]: light passes over the new price.
  final bool reported;

  @override
  State<StationScreen> createState() => _StationScreenState();
}

class _StationScreenState extends State<StationScreen> {
  late Fuel? _open = widget.open ?? AppScope.read(context).fuel;

  @override
  void initState() {
    super.initState();
    AppScope.read(context).check(widget.station);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), s = widget.station, now = DateTime.now();
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Tint.petrol,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextLink('Back', color: Colors.white, onTap: () => Navigator.pop(context)),
                    TextLink(
                      'Directions',
                      color: Colors.white,
                      onTap: () async {
                        final ok = await openDirections(s, motorcycle: app.settings.motorcycle);
                        if (!ok && context.mounted) toast(context, 'No maps app found on this phone.');
                      },
                    ),
                  ],
                ),
              ),
              Arrive(
                order: 0,
                wait: 60,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.brand, style: type(Txt.title, weight: Txt.strong, color: Colors.white, height: 1.05)),
                      const SizedBox(height: 4),
                      Text(
                        [if (s.place.isNotEmpty) s.place, '${distance(app.metersTo(s))} away'].join(', '),
                        style: type(Txt.body, color: Tint.petrolSoft),
                      ),
                      if (app.source.isSample) Text('Sample prices, not real', style: type(Txt.small, weight: Txt.strong, color: Tint.petrolSoft)),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
                  children: [
                    for (final f in Fuel.values)
                      Swing(
                        order: f.index,
                        wait: 120,
                        child: _Slat(
                          station: s,
                          fuel: f,
                          price: app.priceAt(s, f),
                          now: now,
                          open: _open == f,
                          shine: widget.reported && f == widget.open,
                          onTap: (from) => app.priceAt(s, f) == null ? _log(f, from) : setState(() => _open = _open == f ? null : f),
                          onLog: (from) => _log(f, from),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _log(Fuel f, Rect? from) => Navigator.push(
    context,
    GrowRoute<void>(
      builder: (_) => LogScreen(station: widget.station, fuel: f),
      from: from,
      fromColor: Tint.petrolUp,
      color: Tint.of(context).canvas,
    ),
  );
}

class _Slat extends StatelessWidget {
  const _Slat({
    required this.station,
    required this.fuel,
    required this.price,
    required this.now,
    required this.open,
    required this.shine,
    required this.onTap,
    required this.onLog,
  });
  final Station station;
  final Fuel fuel;
  final Price? price;
  final DateTime now;
  final bool open, shine;
  final ValueChanged<Rect?> onTap, onLog;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), p = price;
    final near = offersNear(app.book, app.prices, fuel, station.spot, 3000, now);
    final cheap = p != null && app.covers(fuel, station.spot, 3000) && near.length > 1 && cheapestOf(near, now)?.station == station;
    const r = Radius.circular(12);
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Tint.petrolUp,
        borderRadius: BorderRadius.vertical(top: fuel == Fuel.values.first ? r : Radius.zero, bottom: fuel == Fuel.values.last ? r : Radius.zero),
      ),
      child: Sheen(
        // Light passes when a driver is added or the price changes under our eyes.
        trigger: p == null ? null : (p.drivers, p.price, p.waiting?.price),
        atStart: shine,
        wait: const Duration(milliseconds: 900),
        strength: .22,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                expanded: p == null ? null : open,
                child: InkWell(
                  onTap: () => onTap(placeOf(context)),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 88),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(fuel.label, style: type(Txt.body, weight: Txt.strong, color: Colors.white)),
                                if (p == null)
                                  Text(
                                    switch (app.missing(station, fuel)) {
                                      Missing.notReported => 'No reports yet',
                                      Missing.loading => 'Loading',
                                      Missing.noSignal => 'No signal, could not load',
                                    },
                                    style: type(Txt.small, color: Tint.petrolSoft),
                                  )
                                else ...[
                                  _Counted(p.drivers, wait: 120 + fuel.index * 65),
                                  Text(
                                    p.isOld(now) ? '${moment(p.at, now)}, may be outdated' : 'Latest: ${moment(p.at, now)}',
                                    style: type(Txt.small, color: Tint.petrolSoft),
                                  ),
                                  if (cheap) Text('Cheapest within 3 km', style: type(Txt.small, weight: Txt.strong, color: Tint.cheap)),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (p == null)
                            Text('Add price', style: type(Txt.body, weight: Txt.strong, color: Colors.white))
                          else
                            MediaQuery.withNoTextScaling(
                              child: PriceText(
                                p,
                                size: 64,
                                color: cheap ? Tint.cheap : Colors.white,
                                fill: Tint.petrolUp,
                                rollIn: true,
                                wait: Duration(milliseconds: 120 + fuel.index * 65),
                                align: Alignment.centerRight,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedSize(
                duration: Move.of(context, const Duration(milliseconds: 300)),
                curve: Move.settle,
                alignment: Alignment.topCenter,
                child: p != null && open
                    ? Arrive(
                        order: 0,
                        rise: -10,
                        child: _Details(station: station, fuel: fuel, price: p, now: now, onLog: () => onLog(placeOf(context))),
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Counts the drivers up while the price beside it gets bolder with them.
class _Counted extends StatelessWidget {
  const _Counted(this.count, {required this.wait});
  final int count, wait;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: Move.still(context) ? count.toDouble() : 1, end: count.toDouble()),
    duration: Move.of(context, Duration(milliseconds: 800 + wait)),
    curve: Interval(wait / (800 + wait), 1, curve: Curves.easeOut),
    builder: (context, v, _) => Text('${drivers(v.round())} reported this', style: type(Txt.small, color: Tint.petrolSoft)),
  );
}

class _Details extends StatefulWidget {
  const _Details({required this.station, required this.fuel, required this.price, required this.now, required this.onLog});
  final Station station;
  final Fuel fuel;
  final Price price;
  final DateTime now;
  final VoidCallback onLog;

  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> {
  late final _past = AppScope.read(context).source.history(widget.station, widget.fuel).catchError((_) => const <PastPrice>[]);
  bool _sending = false;

  Future<void> _agree(double price) async {
    setState(() => _sending = true);
    await sendReport(context, widget.station, widget.fuel, price);
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), p = widget.price, s = app.settings, buy = app.purchase(p), w = p.waiting;
    final old = p.isOld(widget.now), reported = !old && app.isMine(widget.station, widget.fuel, p.price);
    final (headline, detail) = s.tank - s.left < .05
        ? ('Your tank is full', '${liters(s.tank)} tank')
        : s.budget == null || buy.overflows
        ? ('₱${pesos(buy.pesos)} for a full tank', '${liters(buy.liters)} to add to your ${liters(s.tank)} tank')
        : ('₱${pesos(buy.pesos)} gets ${liters(buy.liters)}', 'Your ${liters(s.tank)} tank ends up ${(buy.levelAfter * 100).round()}% full');
    final line = BorderSide(color: Colors.white.withValues(alpha: .22));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            child: InkWell(
              onTap: () => Navigator.push(
                context,
                GrowRoute<void>(
                  builder: (_) => TankScreen(offer: Offer(widget.station, p, app.metersTo(widget.station))),
                  from: placeOf(context),
                  fromColor: Tint.petrolUp,
                  color: Tint.of(context).canvas,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(headline, style: type(Txt.lead, weight: Txt.strong, color: Colors.white, height: 1.15)),
                          Text(detail, style: type(Txt.small, color: Tint.petrolSoft)),
                        ],
                      ),
                    ),
                    Text('Edit', style: type(Txt.body, weight: Txt.strong, color: Colors.white, decoration: TextDecoration.underline)),
                  ],
                ),
              ),
            ),
          ),
          if (w != null && !old)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(border: Border(top: line, bottom: line)),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      app.isMine(widget.station, widget.fuel, w.price)
                          ? 'You saw ${w.price.toStringAsFixed(2)}. It needs one more driver.'
                          : '${drivers(w.drivers)} saw ${w.price.toStringAsFixed(2)}, ${moment(w.at, widget.now)}',
                      style: type(Txt.small, color: Colors.white),
                    ),
                  ),
                  if (!app.isMine(widget.station, widget.fuel, w.price)) ...[
                    const SizedBox(width: 8),
                    BigButton('I saw it too', color: Colors.white, onColor: Tint.petrol, onTap: _sending ? null : () => _agree(w.price)),
                  ],
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: reported
                    ? Text('You reported this', style: type(Txt.body, weight: Txt.strong, color: Colors.white))
                    : BigButton('Same price', color: Colors.white, onColor: Tint.petrol, busy: _sending, onTap: () => _agree(p.price)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: BigButton('Price changed', outline: true, onColor: Colors.white, onTap: widget.onLog),
              ),
            ],
          ),
          FutureBuilder(
            future: _past,
            builder: (context, snap) => Column(
              children: [
                const SizedBox(height: 12),
                for (final (i, h) in (snap.data ?? const <PastPrice>[]).indexed)
                  Arrive(
                    order: i,
                    wait: 80,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(border: Border(top: line)),
                      child: Row(
                        children: [
                          SizedBox(width: h.price < 100 ? 76 : 92, child: Text(h.price.toStringAsFixed(2), style: figures(29, weight: weightFor(h.drivers), color: Colors.white))),
                          Expanded(child: Text(drivers(h.drivers), style: type(Txt.small, color: Colors.white))),
                          Text(span(h.from, h.to), style: type(Txt.small, color: Tint.petrolSoft)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Sends a report and says what it did. True when it went through.
Future<bool> sendReport(BuildContext context, Station s, Fuel f, double price) async {
  final app = AppScope.read(context), shown = app.priceAt(s, f);
  try {
    final outcome = await app.report(s, f, price);
    ride.reload();
    HapticFeedback.mediumImpact();
    if (!context.mounted) return true;
    final n = app.priceAt(s, f)?.drivers ?? 1, peso = price.toStringAsFixed(2);
    toast(context, switch (outcome) {
      Outcome.backed => n == 1 ? 'Reported.' : 'Reported. ${drivers(n)} now agree on $peso.',
      Outcome.first => 'Reported. You are the first this week.',
      Outcome.replaced => 'Reported. $peso is now the price here.',
      Outcome.corrected => 'Corrected to $peso.',
      Outcome.waiting => 'Reported. It replaces ${shown?.price.toStringAsFixed(2)} once another driver agrees.',
    });
    return true;
  } on ReportProblem catch (e) {
    if (context.mounted) toast(context, e.message);
    return false;
  }
}
