import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/prices.dart';
import '../data/stations.dart';
import '../ui/meter.dart';
import '../ui/motion.dart';
import '../ui/tint.dart';
import '../ui/parts.dart';
import '../ui/words.dart';
import 'station_screen.dart';

/// Four digits and a tap: 6 3 7 5 is 63.75. No gas costs less than 20 pesos, so
/// a 1 in front can only be the start of a hundred: 1 0 5 5 0 is 105.50.
class LogScreen extends StatefulWidget {
  const LogScreen({super.key, required this.station, required this.fuel});
  final Station station;
  final Fuel fuel;

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  late Station _station = widget.station;
  late Fuel _fuel = widget.fuel;
  String _typed = '';
  int get _digits => _typed.startsWith('1') ? 5 : 4;
  bool _picking = false, _sending = false;
  int _refused = 0;
  final _button = GlobalKey();

  @override
  void initState() {
    super.initState();
    AppScope.read(context).check(_station);
    clearToast(context);
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    final station = _station, fuel = _fuel, ok = await sendReport(context, station, fuel, int.parse(_typed) / 100);
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (!ok) _refused++;
    });
    if (!ok) return;
    // Back to this station's board, whichever way the rider came in. The
    // button turns into it.
    final from = placeOf(_button.currentContext!);
    Navigator.of(context).pushAndRemoveUntil(
      GrowRoute<void>(
        builder: (_) => StationScreen(station: station, open: fuel, reported: true),
        from: from,
        color: Tint.petrol,
      ),
      (r) => r.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), ink = Tint.of(context), last = app.priceAt(_station, _fuel), now = DateTime.now();
    final full = _typed.length == _digits, value = full ? int.parse(_typed) / 100 : 0.0;
    final odd = full && (last != null ? (value - last.price).abs() > 8 : value < 40 || value > 120);
    final whole = _digits - 2, zeros = _typed.padRight(_digits, '0'), shown = '${zeros.substring(0, whole)}.${zeros.substring(whole)}';
    Color tone(int i) => i < _typed.length ? ink.text : ink.rule;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Align(alignment: Alignment.centerLeft, child: TextLink('Cancel', onTap: () => Navigator.pop(context))),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Already large, so it leaves the room to the price below.
                        Text(
                          _picking ? 'Which station?' : _station.brand,
                          textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.1),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type(Txt.title, weight: Txt.strong, color: ink.text, height: 1.1),
                        ),
                        Text(
                          _picking ? 'Closest first' : [if (_station.place.isNotEmpty) _station.place, '${distance(app.metersTo(_station))} away'].join(', '),
                          style: type(Txt.small, color: ink.soft),
                        ),
                      ],
                    ),
                  ),
                  if (!_picking) TextLink('Change', underline: true, onTap: () => setState(() => _picking = true)),
                ],
              ),
            ),
            if (_picking)
              Expanded(
                child: ListView(
                  children: [
                    for (final s in app.book.near(app.me ?? _station.spot, 3000).take(15))
                      InkWell(
                        onTap: () {
                          setState(() {
                            _station = s;
                            _picking = false;
                          });
                          app.check(s);
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 64),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(border: Border(top: BorderSide(color: ink.rule))),
                          child: Row(
                            children: [
                              Expanded(child: Text(s.title, style: type(Txt.body, weight: Txt.strong, color: ink.text))),
                              const SizedBox(width: 12),
                              Text(distance(app.metersTo(s)), style: type(Txt.small, color: ink.soft)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              )
            else ...[
              DecoratedBox(
                decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: ink.rule))),
                child: FuelBar(
                  fuel: _fuel,
                  onPick: (f) => setState(() {
                    _fuel = f;
                    _typed = '';
                  }),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: FittedBox(
                          child: Shake(
                            count: _refused,
                            child: Meter(
                              shown,
                              size: 170,
                              weight: 640,
                              color: ink.text,
                              inks: [for (var i = 0; i < whole; i++) tone(i), tone(whole), tone(whole), tone(whole + 1)],
                              label: _typed.isEmpty ? 'No price yet' : '$shown pesos per liter',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        odd
                            ? last == null
                                  ? 'That is unusual for gas. Check the number.'
                                  : 'The last report was ${last.price.toStringAsFixed(2)}. Check the number and the fuel.'
                            : last == null
                            ? switch (app.missing(_station, _fuel)) {
                                Missing.notReported => 'Nobody has reported this fuel here yet.',
                                Missing.loading => 'Checking the last report.',
                                Missing.noSignal => 'No signal, so the last report could not load.',
                              }
                            : 'Last report: ${last.price.toStringAsFixed(2)} from ${drivers(last.drivers)}, ${day(last.at, now)}',
                        textAlign: TextAlign.center,
                        style: type(Txt.small, weight: odd ? Txt.strong : Txt.plain, color: odd ? ink.warn : ink.soft),
                      ),
                    ],
                  ),
                ),
              ),
              NumberPad(
                onKey: (k) => setState(() {
                  if (k == 'Delete') {
                    if (_typed.isNotEmpty) _typed = _typed.substring(0, _typed.length - 1);
                  } else if (_typed.length < _digits) {
                    _typed += k;
                  }
                }),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: BigButton(
                  key: _button,
                  full ? 'Report ₱${value.toStringAsFixed(2)}' : 'Type the pump price',
                  busy: _sending,
                  onTap: full && value >= 20 && value <= 200 ? _send : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
