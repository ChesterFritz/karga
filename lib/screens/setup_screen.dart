import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../data/prices.dart';
import '../data/settings.dart';
import '../ui/motion.dart';
import '../ui/tint.dart';
import '../ui/parts.dart';
import 'tank_screen.dart';

/// Two questions on first launch, both one tap, both changeable later.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.onDone});
  final FutureOr<void> Function() onDone;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  bool _fuelNext = false;

  void _drive(Vehicle v) {
    HapticFeedback.selectionClick();
    AppScope.read(context).settings.setVehicle(v.name, v.tank, motorcycle: v.motorcycle);
    setState(() => _fuelNext = true);
  }

  Future<void> _fill(Fuel f) async {
    HapticFeedback.mediumImpact();
    final app = AppScope.read(context)..setFuel(f);
    await app.settings.setReady();
    await widget.onDone();
    await app.locate(ask: true);
  }

  static List<Widget> _oneByOne(List<Widget> rows) => [for (final (i, row) in rows.indexed) i < 13 ? Arrive(order: i, rise: 28, child: row) : row];

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context);
    Widget head(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(t, style: type(Txt.body, weight: Txt.strong, color: ink.soft)),
    );
    return Scaffold(
      body: SafeArea(
        child: ListView(
          key: ValueKey(_fuelNext),
          children: _oneByOne([
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 32, 16, 0),
              child: Text(_fuelNext ? 'What do you fill it with?' : 'What do you drive?', style: type(Txt.title, weight: Txt.strong, color: ink.text, height: 1.05)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Text(
                _fuelNext ? 'You can switch any time at the top of the map.' : 'Karga uses your tank size to show what filling up costs. It stays on your phone.',
                style: type(Txt.body, color: ink.soft, height: 1.35),
              ),
            ),
            if (_fuelNext)
              for (final f in Fuel.values)
                InkWell(
                  onTap: () => _fill(f),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 72),
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: ink.rule))),
                    child: Text(f.label, style: type(Txt.lead, weight: Txt.strong, color: ink.text)),
                  ),
                )
            else ...[
              head('Motorcycles'),
              for (final v in motorcycles) VehicleRow(v, onTap: () => _drive(v)),
              VehicleRow(const Vehicle('Another motorcycle', 5.5, motorcycle: true), onTap: () => _drive(const Vehicle('', 5.5, motorcycle: true))),
              head('Cars'),
              for (final v in cars) VehicleRow(v, onTap: () => _drive(v)),
              VehicleRow(const Vehicle('Another car', 45), onTap: () => _drive(const Vehicle('', 45))),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Text('Not listed? Pick the last one and type your tank size later.', style: type(Txt.small, color: ink.soft)),
              ),
            ],
            if (_fuelNext)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Align(alignment: Alignment.centerLeft, child: TextLink('Back', onTap: () => setState(() => _fuelNext = false))),
              ),
          ]),
        ),
      ),
    );
  }
}
