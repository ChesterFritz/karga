import 'dart:async';
import 'dart:io';
import 'dart:ui' show GestureSettings;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:karga/app_state.dart';
import 'package:karga/data/about.dart';
import 'package:karga/data/price_source.dart';
import 'package:karga/data/prices.dart';
import 'package:karga/data/saver.dart';
import 'package:karga/data/settings.dart';
import 'package:karga/data/stations.dart';
import 'package:karga/screens/home_screen.dart';
import 'package:karga/screens/log_screen.dart';
import 'package:karga/screens/ride_screen.dart';
import 'package:karga/screens/settings_screen.dart';
import 'package:karga/screens/setup_screen.dart';
import 'package:karga/screens/station_screen.dart';
import 'package:karga/screens/tank_screen.dart';
import 'package:karga/screens/text_screen.dart';
import 'package:karga/ride/ride_control.dart';
import 'package:karga/ride/ride_engine.dart';
import 'package:karga/ui/dusk.dart';
import 'package:karga/ui/glide.dart';
import 'package:karga/ui/liquid.dart';
import 'package:karga/ui/meter.dart';
import 'package:karga/ui/motion.dart';
import 'package:karga/ui/parts.dart';
import 'package:karga/ui/price_text.dart';
import 'package:karga/ui/tint.dart';
import 'package:shared_preferences/shared_preferences.dart';

const here = Spot(14.65, 121.02);
final book = StationBook(const [
  Station(index: 0, id: 'a', brand: 'Cleanfuel', place: 'Baler Street', spot: Spot(14.6505, 121.02)),
  Station(index: 1, id: 'b', brand: 'Shell', place: 'West Avenue', spot: Spot(14.655, 121.02)),
]);

/// Prices held in memory, with the real reporting rules.
class FakeSource implements PriceSource {
  FakeSource(this.prices, {this.problem});
  final PriceMap prices;
  String? problem;
  bool noSignal = false;

  /// Holds answers back until completed.
  Completer<void>? slow;
  final asked = <Fuel>[];
  final sent = <(String, Fuel, double)>[];
  List<PastPrice> past = const [];

  @override
  bool get isSample => false;
  @override
  Future<PriceMap> near(Spot center, double meters, Fuel fuel) async {
    asked.add(fuel);
    if (noSignal) throw Exception('no signal');
    final found = {for (final e in prices.entries) if (e.value[fuel] case final p?) e.key: {fuel: p}};
    await slow?.future;
    return found;
  }

  @override
  Future<Map<Fuel, Price>> at(Station station) async {
    if (noSignal) throw Exception('no signal');
    final found = {...?prices[station.id]};
    await slow?.future;
    return found;
  }

  @override
  Future<List<PastPrice>> history(Station station, Fuel fuel) async => past;
  @override
  Future<(Price, Outcome)> report(Station s, Fuel f, double price, Spot? from) async {
    if (problem case final p?) throw ReportProblem(p);
    sent.add((s.id, f, price));
    final r = applyReport(prices[s.id]?[f], price, DateTime.now());
    (prices[s.id] ??= {})[f] = r.$1;
    await MyReports.add(s.id, f, price);
    return r;
  }
}

Price fresh(double p, int n, {Waiting? waiting}) => Price(price: p, drivers: n, at: DateTime.now(), since: DateTime.now(), waiting: waiting);

/// Like the real plugin, it hands out one shared stream until the last listener has left.
class FakeGps extends GeolocatorPlatform {
  final asked = <int>[];
  StreamController<Position>? _fixes;
  Stream<Position>? _shared;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    if (_shared case final s?) return s;
    asked.add(locationSettings!.distanceFilter);
    _fixes = StreamController<Position>();
    return _shared = _fixes!.stream.asBroadcastStream(onCancel: (s) {
      s.cancel();
      _shared = null;
    });
  }

  void at(Spot s) => _fixes!.add(Position(
    latitude: s.lat, longitude: s.lon, timestamp: DateTime.now(), accuracy: 5, altitude: 0, //
    altitudeAccuracy: 0, heading: 0, headingAccuracy: 0, speed: 0, speedAccuracy: 0,
  ));
}

void main() {
  late AppState app;
  late FakeSource source;

  Future<void> open(WidgetTester t, Widget screen, {Size size = const Size(411, 914), double text = 1, Map<String, Object> saved = const {}, bool wait = true, bool load = true, bool settle = true}) async {
    for (final (family, file) in [('Sofia', 'SofiaSans'), ('SofiaXC', 'SofiaSansXC')]) {
      await (FontLoader(family)..addFont(rootBundle.load('assets/fonts/$file.ttf'))).load();
    }
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'tank': 5.5, 'left': 1.5, 'motorcycle': true, ...saved});
    app = AppState(book: book, source: source, settings: await Settings.load())
      ..me = here
      ..center = here;
    final first = load ? app.refresh() : Future<void>.value();
    if (wait) await first;
    await t.pumpWidget(AppScope(
      state: app,
      child: ByLook(
        child: MaterialApp(
          theme: Tint.day.theme(),
          darkTheme: Tint.night.theme(),
          builder: (c, w) => MediaQuery.withClampedTextScaling(
            minScaleFactor: text,
            maxScaleFactor: text,
            child: StillWhenSaving(child: Dusk(child: w!)),
          ),
          home: Builder(builder: (c) => Scaffold(body: TextButton(onPressed: () => Navigator.push(c, MaterialPageRoute<void>(builder: (_) => screen)), child: const Text('go')))),
        ),
      ),
    ));
    await t.tap(find.text('go'));
    if (settle) await t.pumpAndSettle();
    for (var i = 0; !settle && i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100)); // something is still moving
    }
  }

  setUp(() => source = FakeSource({
    'a': {Fuel.premium: fresh(62.5, 4)},
    'b': {Fuel.premium: fresh(66, 14, waiting: Waiting(65.4, 1, DateTime.now()))},
  }));
  /// A price board in a fresh app, with what [open] has already loaded.
  Future<void> board(WidgetTester t, Station s) =>
      t.pumpWidget(AppScope(state: app, child: MaterialApp(key: UniqueKey(), theme: Tint.day.theme(), home: StationScreen(station: s))));
  Offer offer() => Offer(book['a']!, source.prices['a']![Fuel.premium]!, 55);

  testWidgets('only the chosen fuel is loaded, and another one when it is picked', (t) async {
    source.prices['b']![Fuel.diesel] = fresh(58, 3);
    await open(t, const SizedBox());
    expect(source.asked, [Fuel.premium]);
    expect((app.priceAt(book['b']!, Fuel.premium)?.price, app.priceAt(book['b']!, Fuel.diesel)), (66, null));
    expect(app.missing(book['b']!, Fuel.diesel), Missing.loading);
    app.setFuel(Fuel.diesel);
    await t.pumpAndSettle();
    expect(app.nearby.single.price.price, 58);
    expect(app.priceAt(book['b']!, Fuel.premium)?.price, 66);
    // Nothing is asked twice within a few minutes.
    app.setFuel(Fuel.premium);
    app.setFuel(Fuel.diesel);
    await t.pumpAndSettle();
    expect(source.asked, [Fuel.premium, Fuel.diesel]);
  });

  testWidgets('a fuel picked while another one loads is not forgotten', (t) async {
    source.prices['b']![Fuel.diesel] = fresh(58, 3);
    source.slow = Completer();
    await open(t, const SizedBox(), wait: false);
    app.setFuel(Fuel.diesel);
    await t.pump();
    expect(source.asked, [Fuel.premium]);
    source.slow!.complete();
    await t.pumpAndSettle();
    expect(source.asked, [Fuel.premium, Fuel.diesel]);
    expect(app.nearby.single.price.price, 58);
    expect(app.loading, isFalse);
  });

  testWidgets('a price board loads every fuel, and never calls a missing one unreported before it knows', (t) async {
    source.prices['b']![Fuel.diesel] = fresh(58, 3);
    await open(t, const SizedBox());
    source.slow = Completer();
    await board(t, book['b']!);
    await t.pump();
    expect(find.text('Loading'), findsNWidgets(4));
    expect(find.text('No reports yet'), findsNothing);
    source.slow!.complete();
    await t.pumpAndSettle();
    expect(find.text('3 drivers reported this'), findsOneWidget);
    expect(find.text('No reports yet'), findsNWidgets(3));
  });

  testWidgets('without a signal, the board and the log screen say so', (t) async {
    await open(t, const SizedBox());
    source.noSignal = true;
    await board(t, book['b']!);
    await t.pumpAndSettle();
    expect(find.text('No signal, could not load'), findsNWidgets(4));
    expect(find.text('14 drivers reported this'), findsOneWidget);
    await t.tap(find.text('Diesel'));
    await t.pumpAndSettle();
    expect(find.text('No signal, so the last report could not load.'), findsOneWidget);
  });

  testWidgets('cheapest is only claimed where every nearby price was loaded', (t) async {
    source.prices['a']![Fuel.diesel] = fresh(60, 4);
    source.prices['b']![Fuel.diesel] = fresh(58, 3);
    await open(t, const SizedBox());
    await app.check(book['a']!);
    await board(t, book['b']!);
    await t.pumpAndSettle();
    // Two diesel prices are known from two boards, but a third station could be cheaper.
    expect(find.text('Cheapest within 3 km'), findsNothing);
    app.setFuel(Fuel.diesel);
    await t.pumpAndSettle();
    expect(find.text('Cheapest within 3 km'), findsOneWidget);
  });

  testWidgets('a slow answer does not undo a report', (t) async {
    await open(t, const SizedBox());
    source.slow = Completer();
    final checking = app.check(book['b']!), refreshing = app.refresh();
    await app.report(book['b']!, Fuel.premium, 66);
    source.slow!.complete();
    await Future.wait([checking, refreshing]);
    expect(app.priceAt(book['b']!, Fuel.premium)!.drivers, 15);
  });

  testWidgets('one tap confirms a price, once', (t) async {
    await open(t, StationScreen(station: book['b']!));
    expect(find.text('14 drivers reported this'), findsOneWidget);
    await t.tap(find.text('Same price'));
    await t.pumpAndSettle();
    expect(find.text('15 drivers reported this'), findsOneWidget);
    expect(find.text('You reported this'), findsOneWidget);
    expect(find.text('Same price'), findsNothing);
  });

  testWidgets('a second driver confirms a new price', (t) async {
    await open(t, StationScreen(station: book['b']!));
    await t.tap(find.text('I saw it too'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('65.40')), findsWidgets);
    expect(find.text('2 drivers reported this'), findsOneWidget);
  });

  testWidgets('logging a price takes four digits and lands on the board', (t) async {
    await open(t, LogScreen(station: book['a']!, fuel: Fuel.premium));
    for (final d in ['6', '2', '1', '9']) {
      await t.tap(find.text(d).last);
    }
    await t.pump();
    await t.tap(find.text('Delete'));
    await t.tap(find.text('0').last);
    await t.pump();
    await t.tap(find.text('Report ₱62.10'));
    await t.pumpAndSettle();
    expect(source.sent, [('a', Fuel.premium, 62.10)]);
    expect(find.byType(StationScreen), findsOneWidget);
    expect(find.text('You saw 62.10. It needs one more driver.'), findsOneWidget);
    expect(find.textContaining('once another driver agrees'), findsOneWidget);
  });

  testWidgets('a 1 in front starts a price over 100 pesos', (t) async {
    await open(t, LogScreen(station: book['a']!, fuel: Fuel.premiumDiesel));
    for (final (d, says) in [('1', 'Type the pump price'), ('0', 'Type the pump price'), ('5', 'Type the pump price'), ('5', 'Type the pump price'), ('0', 'Report ₱105.50'), ('7', 'Report ₱105.50')]) {
      await t.tap(find.text(d).last);
      await t.pump();
      expect(find.text(says), findsOneWidget);
    }
    await t.tap(find.text('Report ₱105.50'));
    await t.pumpAndSettle();
    expect(source.sent, [('a', Fuel.premiumDiesel, 105.50)]);
  });

  testWidgets('a failed report keeps what was typed', (t) async {
    source.problem = 'Not sent. Check your signal and try again.';
    await open(t, LogScreen(station: book['a']!, fuel: Fuel.premium));
    for (final d in ['6', '2', '1', '9']) {
      await t.tap(find.text(d).last);
    }
    await t.pump();
    await t.tap(find.text('Report ₱62.19'));
    await t.pumpAndSettle();
    expect(find.text('Not sent. Check your signal and try again.'), findsOneWidget);
    expect(find.text('Report ₱62.19'), findsOneWidget);
  });

  testWidgets('odd prices get a warning', (t) async {
    await open(t, LogScreen(station: book['a']!, fuel: Fuel.premium));
    for (final d in ['9', '9', '9', '9']) {
      await t.tap(find.text(d).last);
    }
    await t.pump();
    expect(find.textContaining('Check the number and the fuel'), findsOneWidget);
  });

  testWidgets('full tank, ₱100 and ₱500 on a motorcycle', (t) async {
    await open(t, TankScreen(offer: offer()));
    expect(find.text('Cost of a full tank'), findsOneWidget);
    expect(find.bySemanticsLabel('₱250'), findsOneWidget); // 4 L at 62.50
    await t.tap(find.text('₱100'));
    await t.pumpAndSettle();
    expect(find.text('₱100 gets you'), findsOneWidget);
    expect(find.bySemanticsLabel('1.6 L'), findsOneWidget);
    await t.tap(find.text('₱500'));
    await t.pumpAndSettle();
    expect(find.text('Your tank only has room for'), findsOneWidget);
    expect(find.bySemanticsLabel('₱250'), findsOneWidget);
  });

  testWidgets('dragging the gauge sets the liters and never moves the gauge', (t) async {
    await open(t, TankScreen(offer: offer()));
    final before = t.getRect(find.byType(TankGauge));
    final g = await t.startGesture(before.center);
    await t.pump(const Duration(milliseconds: 200));
    await g.moveTo(Offset(before.center.dx, before.top + before.height * .25));
    await t.pump();
    expect(app.settings.left, closeTo(4.1, .11));
    await g.moveTo(before.topCenter - const Offset(0, 40));
    await t.pump();
    expect(app.settings.left, 5.5);
    expect(t.getRect(find.byType(TankGauge)), before);
    await g.up();
    await t.pumpAndSettle();
    expect(find.text('Your tank is full'), findsOneWidget);
  });

  testWidgets('typing liters, amounts and picking a vehicle', (t) async {
    await open(t, TankScreen(offer: offer()));
    await t.tap(find.text('Left in tank'));
    await t.pumpAndSettle();
    await t.tap(find.text('9').last);
    await t.pump();
    expect(find.textContaining('Your tank holds 5.5 L'), findsOneWidget);
    await t.tap(find.text('Delete'));
    await t.tap(find.text('2').last);
    await t.tap(find.text('.').last);
    await t.tap(find.text('5').last);
    await t.pump();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(app.settings.left, 2.5);

    await t.tap(find.text('Other'));
    await t.pumpAndSettle();
    for (final d in ['1', '5', '0']) {
      await t.tap(find.text(d).last);
    }
    await t.pump();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(app.settings.budget, 150);
    expect(find.text('₱150 gets you'), findsOneWidget);

    await t.tap(find.text('Tank size'));
    await t.pumpAndSettle();
    await t.tap(find.text('Yamaha NMAX'));
    await t.pumpAndSettle();
    expect(app.settings.tank, 7.1);
    expect(app.settings.left / 7.1, closeTo(2.5 / 5.5, .01)); // the level stays where it was
  });

  testWidgets('setup asks two things', (t) async {
    var done = false;
    await open(t, SetupScreen(onDone: () => done = true));
    await t.tap(find.text('Honda Click'));
    await t.pumpAndSettle();
    await t.tap(find.text('Regular 91'));
    await t.pumpAndSettle();
    expect((done, app.settings.ready, app.settings.tank, app.fuel), (true, true, 5.5, Fuel.regular));
  });

  for (final (id, count) in [('a', 1), ('b', 0)]) {
    testWidgets('says in words which price is the cheapest: $id', (t) async {
      await open(t, StationScreen(station: book[id]!));
      expect(find.text('Cheapest within 3 km'), findsNWidgets(count));
    });
  }

  testWidgets('the typed price stays readable on a small phone with large text', (t) async {
    await open(t, LogScreen(station: book['a']!, fuel: Fuel.premium), size: const Size(360, 640), text: 1.6);
    expect(t.getRect(find.bySemanticsLabel('No price yet')).height, greaterThan(48));
  });

  testWidgets('riding turns the screen yellow near the station, and back', (t) async {
    addTearDown(() => ride
      ..on = false
      ..status = null);
    void at(double m) => (ride
          ..on = true
          ..status = RideStatus(stationId: 'a', meters: m, price: 62.5, drivers: 4, found: true))
        .notifyListeners();
    ride
      ..on = true
      ..status = const RideStatus(stationId: 'a', meters: 1800, price: 62.5, drivers: 4, found: true);
    for (final size in [const Size(411, 914), const Size(360, 640)]) {
      await open(t, const RideScreen(), size: size, text: size.width < 400 ? 1.6 : 1);
      Color back() => t
          .widgetList<ColoredBox>(find.ancestor(of: find.text('Directions'), matching: find.byType(ColoredBox)))
          .map((b) => b.color)
          .firstWhere((c) => c == Tint.petrol || c == Tint.cheap);
      expect((find.text('1.8 km').evaluate().length, back()), (1, Tint.petrol));
      at(420);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Directions'), findsNWidgets(2)); // half way up, both pages show
      await t.pumpAndSettle();
      expect((find.text('420 m').evaluate().length, back()), (1, Tint.cheap));
      at(560); // just outside 500 m: GPS wavers, the colour does not
      await t.pumpAndSettle();
      expect(back(), Tint.cheap);
      at(1800);
      await t.pumpAndSettle();
      expect((find.text('Directions').evaluate().length, back()), (1, Tint.petrol));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('home claims nothing before it has asked', (t) async {
    await open(t, const HomeScreen(), load: false, settle: false);
    expect(find.textContaining('Nobody has logged'), findsNothing);
    expect(find.textContaining('Turn on location'), findsNothing);
    await app.refresh();
    await t.pumpAndSettle();
    expect(find.text('Cheapest'), findsOneWidget);
  });

  for (final still in [false, true]) {
    testWidgets('the map can take the whole screen, and gives it back${still ? ', without animations' : ''}', (t) async {
      if (still) {
        t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      // As on a real phone, where the list starts moving after 8 points, not Flutter's 18.
      t.view.gestureSettings = const GestureSettings(physicalTouchSlop: 8);
      for (final (size, text) in [(const Size(411, 914), 1.0), (const Size(360, 640), 1.6)]) {
        await open(t, const HomeScreen(), size: size, text: text);
        final edit = find.text('Edit'), log = find.text('Log a price'), back = find.text('Show prices'), place = t.getTopLeft(edit).dy;
        void prices(bool there) {
          expect(t.getTopLeft(edit).dy, there ? place : greaterThan(size.height));
          expect(t.getTopLeft(log).dy, there ? lessThan(size.height) : greaterThan(size.height));
          expect(back, there ? findsNothing : findsOneWidget);
          expect(t.takeException(), isNull);
        }

        prices(true);
        await t.tap(find.bySemanticsLabel('Full map'));
        await t.pumpAndSettle();
        prices(false);
        expect(t.getRect(find.widgetWithText(BigButton, 'Show prices')).bottom, lessThanOrEqualTo(size.height));
        await t.tap(back);
        await t.pumpAndSettle();
        prices(true);
        // The top of the sheet can be pulled down, and the phone's back brings it up again.
        await t.timedDrag(edit, const Offset(0, 320), const Duration(milliseconds: 600));
        await t.pumpAndSettle();
        prices(false);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
        prices(true);
        // A small pull is not enough.
        await t.timedDrag(edit, const Offset(0, 40), const Duration(milliseconds: 400));
        await t.pumpAndSettle();
        prices(true);
        // Pulling the list itself still asks for new prices.
        final asked = source.asked.length;
        await t.drag(find.text('Cheapest'), const Offset(0, 300));
        await t.pumpAndSettle();
        prices(true);
        expect(source.asked.length, greaterThan(asked));
        await t.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('a message on home leaves its buttons free', (t) async {
    await open(t, const HomeScreen());
    toast(t.element(find.text('Log a price')), 'Reported. It replaces 66.05 once another driver agrees.');
    await t.pumpAndSettle();
    expect(t.getRect(find.byType(SnackBar)).bottom, lessThanOrEqualTo(t.getRect(find.byType(BigButton).first).top));
    await t.tap(find.text('Log a price'));
    await t.pumpAndSettle();
    expect(find.byType(LogScreen), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing); // and it is gone from the next page
  });

  // The map itself is drawn by the phone, so it stays empty here.
  for (final still in [false, true]) {
    testWidgets('home opens and its prices pull up over the map${still ? ', without animations' : ''}', (t) async {
      if (still) {
        t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      for (final (size, text) in [(const Size(411, 914), 1.0), (const Size(360, 640), 1.6)]) {
        await open(t, const HomeScreen(), size: size, text: text, saved: {'budget': 100});
        expect(t.takeException(), isNull);
        final before = t.getTopLeft(find.text('Edit')).dy;
        await t.fling(find.text('Edit'), const Offset(0, -300), 1200);
        await t.pumpAndSettle();
        expect(t.getTopLeft(find.text('Edit')).dy, lessThan(before));
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      }
    });
  }

  // What a rider sees is what is painted, so the wheels must end on the right digits.
  testWidgets('a rolling number can be interrupted and still ends right', (t) async {
    Future<void> show(String s) => t.pumpWidget(Center(
      child: Directionality(textDirection: TextDirection.ltr, child: Meter(s, size: 40, weight: 700, color: Colors.black, rollIn: true)),
    ));
    final state = find.byType(Meter);
    String read() => (t.state(state) as dynamic).reading as String;
    await show('63.75');
    await t.pump(const Duration(milliseconds: 300));
    expect(read(), isNot('63.75'));
    await t.pumpAndSettle();
    expect(read(), '63.75');
    for (final s in ['70.05', '69.95', '100.00', '9.90', '62.10']) {
      await show(s);
      await t.pump(const Duration(milliseconds: 90));
    }
    await t.pumpAndSettle();
    expect(read(), '62.10');
  });

  testWidgets('rows glide from their old place when the order changes', (t) async {
    Future<void> list(List<String> ids, int turn) => t.pumpWidget(MaterialApp(
      home: ListView.builder(
        addRepaintBoundaries: false,
        itemCount: ids.length,
        findChildIndexCallback: (k) => ids.indexOf((k as ValueKey<String>).value),
        itemBuilder: (_, i) => Glide(key: ValueKey(ids[i]), turn: turn, order: i, arriving: false, child: SizedBox(height: 80, child: Text(ids[i]))),
      ),
    ));
    double y(String id) => t.getTopLeft(find.text(id)).dy;
    await list(['a', 'b', 'c'], 1);
    expect(y('c'), 160);
    await list(['c', 'a', 'b'], 2);
    expect((y('c'), y('a')), (160, 0)); // the first frame still shows the old order
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(y('c'), inExclusiveRange(0, 160));
    await t.pumpAndSettle();
    expect((y('c'), y('a'), y('b')), (0, 80, 160));
  });

  testWidgets('a page grows from what was tapped and goes back into it', (t) async {
    await open(t, const SizedBox());
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    unawaited(nav.push(GrowRoute<void>(builder: (_) => const Scaffold(body: Text('board')), from: const Rect.fromLTWH(0, 300, 411, 80), color: Tint.petrol)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(t.getTopLeft(find.text('board')).dy, inExclusiveRange(200, 301));
    nav.pop(); // changed their mind half way
    await t.pumpAndSettle();
    expect(find.text('board'), findsNothing);
  });

  testWidgets('with animations turned off, everything is simply there', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(t, StationScreen(station: book['b']!));
    expect(find.text('14 drivers reported this'), findsOneWidget);
    await board(t, book['b']!);
    await t.pump();
    expect(t.hasRunningAnimations, isFalse);
    expect(find.text('14 drivers reported this'), findsOneWidget);
    for (final screen in [TankScreen(offer: offer()), const RideScreen(), LogScreen(station: book['a']!, fuel: Fuel.premium)]) {
      await t.pumpWidget(AppScope(state: app, child: MaterialApp(key: UniqueKey(), theme: Tint.day.theme(), home: screen)));
      await t.pump();
      expect(t.hasRunningAnimations, isFalse, reason: '$screen');
    }
  });

  testWidgets('the app follows the phone\'s own battery setting', (t) async {
    const phone = MethodChannel('dev.fluttercommunity.plus/battery');
    final calls = t.binding.defaultBinaryMessenger;
    addTearDown(() {
      calls.setMockMethodCallHandler(phone, null);
      saver.value = false;
    });
    calls.setMockMethodCallHandler(phone, (c) async => c.method == 'isInBatterySaveMode');
    await saver.read();
    expect(saver.value, isTrue);
    calls.setMockMethodCallHandler(phone, (c) => throw PlatformException(code: 'UNAVAILABLE'));
    await saver.read();
    expect(saver.value, isTrue, reason: 'a phone that does not answer has not changed its mind');
    calls.setMockMethodCallHandler(phone, (_) async => false);
    await saver.read();
    expect(saver.value, isFalse);
  });

  // Not a widget test: ending a stream takes real time.
  test('while riding, saving battery slows the position only far from the station', () async {
    final calls = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger, gps = FakeGps(), before = GeolocatorPlatform.instance;
    const phone = MethodChannel('dev.fluttercommunity.plus/battery'), news = MethodChannel('dev.fluttercommunity.plus/charging');
    var saving = true;
    calls
      ..setMockMethodCallHandler(phone, (_) async => saving)
      ..setMockMethodCallHandler(news, (_) async => null);
    GeolocatorPlatform.instance = gps;
    addTearDown(() async {
      saving = false;
      await saver.read();
      calls
        ..setMockMethodCallHandler(phone, null)
        ..setMockMethodCallHandler(news, null);
      GeolocatorPlatform.instance = before;
    });
    SharedPreferences.setMockInitialValues({'alertMeters': 500});
    final heard = <double>[];
    final engine = RideEngine(onStatus: (s, _) => heard.add(s.meters), source: source, book: book);
    // On a busy computer things take longer, so wait for them instead of a fixed time.
    Future<void> until(bool Function() done) async {
      for (var i = 0; !done() && i < 500; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await Future<void>.delayed(const Duration(milliseconds: 20)); // time for what should not happen
    }

    Future<void> asks(List<int> paces) async {
      await until(() => gps.asked.length >= paces.length);
      expect(gps.asked, paces);
    }

    Future<void> ride(double meters) async {
      gps.at(Spot(14.6505 - meters / 111320, 121.02));
      await until(() => heard.isNotEmpty && (heard.last - meters).abs() < 5);
      expect(heard.last, closeTo(meters, 5), reason: 'positions still arrive after a change of pace');
    }

    await engine.start();
    await asks([50]);
    await ride(2500);
    await ride(1500);
    await asks([50]);
    await ride(1100); // close enough: full pace
    await asks([50, 20]);
    await ride(1250); // a little back changes nothing
    await asks([50, 20]);
    await ride(1900);
    await asks([50, 20, 50]);
    saving = false;
    await engine.tick();
    await asks([50, 20, 50, 20]);
    await ride(1800);
    await engine.stop();
  });

  testWidgets('saving battery stops all movement and the tilt sensor, also half way', (t) async {
    final tilt = StreamController<double>.broadcast();
    Lean.stream = tilt.stream;
    addTearDown(() {
      Lean.stream = null;
      saver.value = false;
      tilt.close();
    });
    await open(t, TankScreen(offer: offer()), settle: false);
    tilt.add(.4);
    await t.pump(const Duration(milliseconds: 50));
    expect((tilt.hasListener, t.hasRunningAnimations), (true, true));
    saver.value = true;
    await t.pump();
    await t.pump(const Duration(seconds: 1)); // a press or page that had already begun
    expect((tilt.hasListener, t.hasRunningAnimations), (false, false));
    await t.pumpWidget(const SizedBox());

    await open(t, TankScreen(offer: offer()));
    expect((tilt.hasListener, t.hasRunningAnimations), (false, false));
    expect(find.textContaining('1.5 L'), findsWidgets);
    saver.value = false;
    await t.pump();
    expect((tilt.hasListener, t.hasRunningAnimations), (true, true));
    await t.pumpAndSettle();
  });

  for (final (size, text) in const [(Size(411, 914), 1.0), (Size(360, 640), 1.6)]) {
    testWidgets('the riding screen says it is saving battery, ${size.width}', (t) async {
      saver.value = true;
      addTearDown(() {
        saver.value = false;
        ride
          ..on = false
          ..status = null;
      });
      await open(t, const RideScreen(), size: size, text: text);
      expect(find.textContaining('less often until you get near'), findsOneWidget);
      ride
        ..on = true
        ..status = const RideStatus(stationId: 'a', meters: 1800, price: 62.5, drivers: 4, found: true)
        ..notifyListeners();
      await t.pump();
      expect(find.text('Saving battery'), findsOneWidget);
      expect(t.takeException(), isNull);
      saver.value = false;
      await t.pumpAndSettle();
      expect(find.text('Saving battery'), findsNothing);
    });
  }

  testWidgets('the gear opens the settings, also over the full map', (t) async {
    await open(t, const HomeScreen(), size: const Size(360, 640), text: 1.6);
    final gear = find.bySemanticsLabel('Settings');
    expect(t.getSize(gear).shortestSide, greaterThanOrEqualTo(48));
    expect(t.getRect(find.byType(FuelBar)).right, lessThanOrEqualTo(t.getRect(gear).left), reason: 'the fuels scroll beside it, not under it');
    for (final wide in [false, true]) {
      if (wide) await t.tap(find.bySemanticsLabel('Full map'));
      await t.pumpAndSettle();
      await t.tap(gear);
      await t.pumpAndSettle();
      expect(find.text('Same as phone'), findsOneWidget);
      await t.tap(find.text('Back'));
      await t.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsNothing);
    }
    expect(find.text('Show prices'), findsOneWidget, reason: 'the full map is still open');
  });

  Tint inkOf(WidgetTester t, Type page) => Tint.of(t.element(find.byType(page)));

  testWidgets('light and dark can be chosen, stay chosen, and go back to the phone', (t) async {
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    await open(t, const SettingsScreen());
    expect(inkOf(t, SettingsScreen), Tint.day);
    await t.tap(find.text('Dark'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(t.hasRunningAnimations, isTrue, reason: 'night falls from the tapped picture');
    await t.pumpAndSettle();
    expect(inkOf(t, SettingsScreen), Tint.night);
    expect(Theme.of(t.element(find.byType(SettingsScreen))).brightness, Brightness.dark);
    expect((await Settings.load()).look, Look.night);

    await t.tap(find.text('Light'));
    await t.pumpAndSettle();
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark; // as Battery Saver does
    await t.pumpAndSettle();
    expect(inkOf(t, SettingsScreen), Tint.day);
    await t.tap(find.text('Same as phone'));
    await t.pumpAndSettle();
    expect(inkOf(t, SettingsScreen), Tint.night);
    t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await t.pumpAndSettle();
    expect(inkOf(t, SettingsScreen), Tint.day);
  });

  testWidgets('tapping looks in quick succession ends on the last one', (t) async {
    await open(t, const SettingsScreen());
    for (final l in ['Dark', 'Light', 'Dark']) {
      await t.tap(find.text(l));
      await t.pump();
      await t.pump(const Duration(milliseconds: 90));
    }
    await t.pumpAndSettle();
    expect(app.settings.look, Look.night);
    expect(inkOf(t, SettingsScreen), Tint.night);
    expect(t.takeException(), isNull);
  });

  testWidgets('always saving battery works without the phone, and keeps the chosen look at once', (t) async {
    const phone = MethodChannel('dev.fluttercommunity.plus/battery');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, (_) async => false);
    addTearDown(() {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, null);
      saver.always = false;
    });
    await open(t, const SettingsScreen());
    await t.scrollUntilVisible(find.text('Always save battery'), 200, scrollable: find.byType(Scrollable).last);
    await t.tap(find.text('Always save battery'));
    await t.pumpAndSettle();
    expect((saver.value, saver.byPhone, app.settings.saveBattery), (true, false, true));
    await saver.read();
    expect(saver.value, isTrue, reason: 'the phone is not saving, but the driver is');
    await t.scrollUntilVisible(find.text('Dark'), -200, scrollable: find.byType(Scrollable).last);
    await t.tap(find.text('Dark'));
    await t.pump();
    await t.pump();
    expect(inkOf(t, SettingsScreen), Tint.night);
    await t.scrollUntilVisible(find.text('Always save battery'), 200, scrollable: find.byType(Scrollable).last);
    await t.tap(find.text('Always save battery'));
    await t.pumpAndSettle();
    expect((saver.value, app.settings.saveBattery), (false, false));
  });

  testWidgets('deleting my data asks first, then clears everything', (t) async {
    await open(t, const SettingsScreen(), saved: {'ready': true, 'vehicle': 'Honda Click', 'budget': 100, 'look': 'night', 'auth.refresh': 'secret'});
    await app.report(book['b']!, Fuel.premium, 66);
    final list = find.byType(Scrollable).last;
    await t.scrollUntilVisible(find.text('Delete my data'), 200, scrollable: list);
    await t.pumpAndSettle();
    await t.tap(find.text('Delete my data'));
    await t.pumpAndSettle();
    await t.tap(find.text('Keep it'));
    await t.pumpAndSettle();
    expect((app.settings.ready, app.settings.vehicle, app.mine.length), (true, 'Honda Click', 1));

    await t.tap(find.text('Delete my data'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(BigButton, 'Delete my data'));
    await t.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    expect((app.settings.ready, app.settings.look, app.mine.length, app.prices.length), (false, Look.phone, 0, 0));
    expect(find.text('go'), findsOneWidget, reason: 'all pages above the first are closed');
  });

  for (final name in ['terms', 'privacy', 'prices', 'credits']) {
    testWidgets('the text "$name" reads well on a small phone with large text', (t) async {
      final text = File('assets/text/$name.md').readAsStringSync(), blocks = blocksOf(text);
      expect(blocks.where((b) => b.kind == Kind.title).length, 1);
      expect(blocks.first.kind, Kind.title);
      for (final b in blocks) {
        final shown = partsOf(b.text).map((p) => p.text).join();
        expect(shown, isNot(matches(RegExp(r'[\[\]*_`#|<>]|https?:|—|@'))), reason: 'left-over Markdown, a bare address or an email in: $shown');
      }
      await open(t, TextScreen(name, sampleNote: true), size: const Size(360, 640), text: 1.6, wait: false);
      await t.runAsync(() => rootBundle.loadString('assets/text/$name.md'));
      await t.pumpAndSettle();
      expect(find.text(blocks.first.text), findsOneWidget);
      await t.drag(find.byType(ListView), const Offset(0, -20000));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }

  test('the version shown is the version built', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('\nversion: $version+'));
  });

  test('every text and picture the documents link to exists', () {
    for (final f in ['README.md', 'docs/manual.md', 'docs/build.md', 'docs/how-it-works.md', 'NOTICE.md']) {
      final file = File(f);
      for (final m in RegExp(r'(?:\]\(|src="|href=")([^)"\s]+)').allMatches(file.readAsStringSync().replaceAll(RegExp('```.*?```', dotAll: true), ''))) {
        final to = m[1]!.split('#').first;
        if (to.isEmpty || to.startsWith('http')) continue;
        expect(FileSystemEntity.typeSync('${file.parent.path}/$to'), isNot(FileSystemEntityType.notFound), reason: '$f links to $to');
      }
    }
  });

  // Small phone, large text: nothing may overflow.
  final screens = <String, Widget Function()>{
    'station': () => StationScreen(station: book['b']!, open: Fuel.premium),
    'log': () => LogScreen(station: book['a']!, fuel: Fuel.premiumDiesel),
    'tank': () => TankScreen(offer: offer()),
    'ride': () => const RideScreen(),
    'setup': () => SetupScreen(onDone: () {}),
    'settings': () => const SettingsScreen(),
  };
  for (final e in screens.entries) {
    testWidgets('${e.key} fits a small phone with large text', (t) async {
      await open(t, e.value(), size: const Size(360, 640), text: 1.6, saved: {'budget': 100, 'vehicle': 'Mitsubishi Mirage G4'});
      expect(t.takeException(), isNull);
    });
  }

  for (final (name, screen) in [('home', () => const HomeScreen()), ...screens.entries.map((e) => (e.key, e.value))]) {
    for (final (phone, size, text) in [('normal', const Size(411, 914), 1.0), ('small', const Size(360, 640), 1.6)]) {
      testWidgets('$name fits prices over 100 pesos on a $phone phone', (t) async {
        final now = DateTime.now();
        source.prices['a'] = {for (final f in Fuel.values) f: fresh(105.5, 4)};
        source.prices['b'] = {for (final f in Fuel.values) f: fresh(118.88, 30, waiting: Waiting(117.4, 1, now))};
        source.past = [PastPrice(108.88, 24, now.subtract(const Duration(days: 12)), now.subtract(const Duration(days: 8)))];
        await open(t, screen(), size: size, text: text, saved: {'budget': 100}, settle: name != 'home');
        expect(t.takeException(), isNull);
        // Every price stays on one line.
        final prices = find.textContaining(RegExp(r'^\d{3}\.\d\d$'), findRichText: true).evaluate();
        if (name == 'station') expect(find.text('108.88'), findsOneWidget);
        if (name == 'home') {
          final shown = t.widgetList<PriceText>(find.byType(PriceText)).toList();
          expect(shown, isNotEmpty);
          for (final p in shown) {
            final number = TextPainter(text: TextSpan(text: p.price.price.toStringAsFixed(2), style: figures(p.size, weight: 800)), textDirection: TextDirection.ltr)..layout();
            expect(number.width, lessThan(100)); // the yellow box is 108 wide
          }
        }
        for (final p in prices.map((e) => e.renderObject).whereType<RenderParagraph>()) {
          expect(p.size.height, lessThan(p.textScaler.scale(p.text.style!.fontSize!) * 1.9), reason: p.text.toPlainText());
        }
      });
    }
  }
}
