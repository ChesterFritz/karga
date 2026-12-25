import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../app_state.dart';
import '../data/about.dart';
import '../data/prices.dart';
import '../data/saver.dart';
import '../data/settings.dart';
import '../ride/ride_control.dart';
import '../ui/directions.dart';
import '../ui/dusk.dart';
import '../ui/liquid.dart';
import '../ui/motion.dart';
import '../ui/parts.dart';
import '../ui/tint.dart';
import '../ui/words.dart';
import 'ride_screen.dart';
import 'tank_screen.dart';
import 'text_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static void _push(BuildContext row, Widget page, {Color? color}) => Navigator.push(
    row,
    GrowRoute<void>(builder: (_) => page, from: placeOf(row), fromColor: Tint.of(row).canvas, color: color),
  );

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), ink = Tint.of(context), s = app.settings;
    final tank = '${liters(s.tank)} tank';
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Align(alignment: Alignment.centerLeft, child: TextLink('Back', onTap: () => Navigator.pop(context))),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Semantics(
                      header: true,
                      child: Text('Settings', style: type(Txt.title, weight: Txt.strong, color: ink.text, height: 1.08)),
                    ),
                  ),
                  const _Head('Look'),
                  const _Looks(),
                  const _Head('Your ride'),
                  _Row(
                    'Vehicle and tank',
                    note: s.vehicle.isEmpty ? tank : '${s.vehicle}, $tank',
                    onTap: (row) => _push(row, TankScreen(offer: cheapestOf(app.nearby, DateTime.now()))),
                  ),
                  ListenableBuilder(
                    listenable: ride,
                    builder: (context, _) => _Row(
                      'Alerts near cheap gas',
                      note: ride.on ? 'On' : 'Off',
                      onTap: (row) => _push(row, const RideScreen(), color: Tint.petrol),
                    ),
                  ),
                  const _Head('Battery'),
                  _Row(
                    'Always save battery',
                    note: s.saveBattery
                        ? 'Less motion, and your position is read less often.'
                        : 'Off: Karga saves battery when your phone does.',
                    on: s.saveBattery,
                    onTap: (_) {
                      HapticFeedback.selectionClick();
                      s.saveBattery = !s.saveBattery;
                      saver.always = s.saveBattery;
                      app.changed();
                      ride.reload();
                    },
                  ),
                  const _Head('Help'),
                  _Row('How prices work', onTap: (row) => _push(row, const TextScreen('prices'))),
                  _Row('Manual', away: true, onTap: (row) => openPage(row, manual)),
                  _Row('Report a problem', away: true, onTap: (row) => openPage(row, problems)),
                  const _Head('Your data'),
                  _Row('Phone permissions', note: 'Location and notifications', away: true, onTap: (_) => Geolocator.openAppSettings()),
                  _Row('Delete my data', note: 'Clears everything Karga keeps on this phone', onTap: _askToDelete),
                  const _Head('About'),
                  _Row('Terms of service', onTap: (row) => _push(row, const TextScreen('terms', sampleNote: true))),
                  _Row('Privacy policy', onTap: (row) => _push(row, const TextScreen('privacy', sampleNote: true))),
                  _Row('Map data and licenses', onTap: (row) => _push(row, const TextScreen('credits', foot: _AllLicenses()))),
                  _Row('Source code', away: true, onTap: (row) => openPage(row, project)),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: ink.rule))),
                    child: Text(
                      'Karga $version beta${app.source.isSample ? '. Test version with sample prices.' : ''}',
                      style: type(Txt.small, color: ink.soft),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> _askToDelete(BuildContext row) async {
    final app = AppScope.read(row), ink = Tint.of(row), nav = Navigator.of(row), curtain = Curtain.maybeOf(row);
    final sure = await showModalBottomSheet<bool>(
      context: row,
      isScrollControlled: true,
      backgroundColor: ink.canvas,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      sheetAnimationStyle: AnimationStyle(duration: Move.of(row, Move.change), reverseDuration: Move.of(row, Move.close), curve: Move.settle),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Delete your data?', style: type(Txt.title, weight: Txt.strong, color: ink.text, height: 1.08)),
              const SizedBox(height: 12),
              Text(
                'Your vehicle, tank and settings are cleared from this phone, and Karga starts from the beginning. '
                '${app.source.isSample ? 'The prices you logged in this test version go too.' : 'Prices you logged stay for other drivers. They never had your name on them.'}',
                style: type(Txt.body, color: ink.text, height: 1.4),
              ),
              const SizedBox(height: 24),
              BigButton('Delete my data', color: ink.warn, onColor: ink.dark ? Tint.petrol : Colors.white, onTap: () => Navigator.pop(context, true)),
              const SizedBox(height: 8),
              BigButton('Keep it', outline: true, onTap: () => Navigator.pop(context, false)),
            ],
          ),
        ),
      ),
    );
    if (sure != true) return;
    if (ride.on) await ride.stop(); // the service reads the same settings
    void clear() {
      nav.popUntil((route) => route.isFirst);
      unawaited(app.forget());
    }

    curtain == null ? clear() : unawaited(curtain.change(clear));
  }
}

class _Head extends StatelessWidget {
  const _Head(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 28, 16, 8),
    child: Semantics(
      header: true,
      child: Text(text, style: type(Txt.body, weight: Txt.strong, color: Tint.of(context).soft)),
    ),
  );
}

/// One line of the page: something to open, or with [on] something to switch.
class _Row extends StatelessWidget {
  const _Row(this.label, {this.note, this.on, this.away = false, required this.onTap});
  final String label;
  final String? note;
  final bool? on;

  /// Leaves the app.
  final bool away;

  /// Gets the row's own context, to grow the next page from.
  final void Function(BuildContext row) onTap;

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context);
    return Semantics(
      button: on == null && !away,
      link: away,
      toggled: on,
      child: InkWell(
        onTap: () => onTap(context),
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: ink.rule))),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: type(Txt.body, weight: Txt.strong, color: ink.text)),
                    if (note case final n?) Text(n, style: type(Txt.small, color: ink.soft)),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              on == null ? Icon(away ? Icons.open_in_new : Icons.chevron_right, size: away ? 20 : 24, color: ink.soft) : _Switch(on!),
            ],
          ),
        ),
      ),
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch(this.on);
  final bool on;

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context), time = Move.of(context, const Duration(milliseconds: 260));
    return AnimatedContainer(
      duration: time,
      curve: Move.settle,
      width: 56,
      height: 32,
      padding: const EdgeInsets.all(4),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: on ? ink.button : ink.canvas,
        border: Border.all(color: on ? ink.button : ink.soft, width: 2),
        borderRadius: BorderRadius.circular(16),
      ),
      child: AnimatedContainer(
        duration: time,
        width: 20,
        height: 20,
        decoration: BoxDecoration(color: on ? ink.onButton : ink.soft, shape: BoxShape.circle),
      ),
    );
  }
}

/// The three looks, each shown as a small picture of the map in its colours.
class _Looks extends StatelessWidget {
  const _Looks();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), ink = Tint.of(context), chosen = app.settings.look;
    Widget look(Look look, String label) => Expanded(
      child: Builder(
        builder: (context) => Semantics(
          button: true,
          selected: look == chosen,
          child: Press(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                if (look == app.settings.look) return;
                HapticFeedback.selectionClick();
                Dusk.change(context, placeOf(context)!.center, () {
                  app.settings.look = look;
                  app.changed();
                });
              },
              child: Column(
                children: [
                  Container(
                    height: 116,
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12)),
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: look == chosen ? ink.text : ink.rule, width: look == chosen ? 3 : 1.5),
                    ),
                    child: CustomPaint(painter: _LookPainter(look)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 8, 2, 4),
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: type(Txt.small, weight: look == chosen ? Txt.strong : Txt.plain, color: look == chosen ? ink.text : ink.soft, height: 1.15),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          look(Look.phone, 'Same as phone'),
          const SizedBox(width: 12),
          look(Look.day, 'Light'),
          const SizedBox(width: 12),
          look(Look.night, 'Dark'),
        ],
      ),
    );
  }
}

class _LookPainter extends CustomPainter {
  const _LookPainter(this.look);
  final Look look;

  @override
  void paint(Canvas canvas, Size size) {
    _map(canvas, size, look == Look.night ? Tint.night : Tint.day);
    if (look != Look.phone) return;
    canvas.clipPath(Path()..addPolygon([Offset(size.width, 0), Offset(size.width, size.height), Offset(0, size.height)], true));
    _map(canvas, size, Tint.night);
  }

  void _map(Canvas canvas, Size size, Tint ink) {
    final w = size.width, h = size.height;
    Paint fill(Color c) => Paint()..color = c;
    Paint line(Color c, double wide) => Paint()
      ..color = c
      ..strokeWidth = wide
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final big = Path()
      ..moveTo(w * .28, -4)
      ..quadraticBezierTo(w * .3, h * .34, w * .52, h * .8);
    canvas
      ..drawRect(Offset.zero & size, fill(ink.land))
      ..drawRRect(RRect.fromLTRBR(w * .56, -8, w + 8, h * .22, const Radius.circular(8)), fill(ink.park))
      ..drawLine(Offset(-4, h * .46), Offset(w + 4, h * .3), line(ink.road, 4))
      ..drawPath(big, line(ink.roadEdge, 11))
      ..drawPath(big, line(ink.road, 8));

    // Two price signs, one of them the cheapest, and the list below.
    void sign(double x, double y, Color back, Color ink) {
      final board = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y), width: 27, height: 16), const Radius.circular(3));
      canvas
        ..drawLine(Offset(x, y), Offset(x, y + 14), line(back, 2.5))
        ..drawRRect(board, fill(back))
        ..drawLine(Offset(x - 7, y), Offset(x + 7, y), line(ink, 4));
    }

    sign(w * .74, h * .18, ink.sign, ink.text);
    sign(w * .42, h * .34, Tint.cheap, Tint.petrol);
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(0, h * .62, w, h, topLeft: const Radius.circular(9), topRight: const Radius.circular(9)),
      fill(ink.canvas),
    );
    for (var i = 0; i < 2; i++) {
      final y = h * (.74 + i * .16);
      canvas
        ..drawLine(Offset(w * .13, y), Offset(w * .3, y), line(ink.text, 5))
        ..drawLine(Offset(w * .44, y), Offset(w * (i == 0 ? .84 : .72), y), line(ink.soft, 3));
    }
  }

  @override
  bool shouldRepaint(_LookPainter old) => old.look != look;
}

class _AllLicenses extends StatelessWidget {
  const _AllLicenses();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28),
    child: BigButton('Licenses of all parts', outline: true, onTap: () => showLicensePage(context: context, applicationName: 'Karga', applicationVersion: version)),
  );
}
