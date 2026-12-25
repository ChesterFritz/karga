import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';

import 'data/price_source.dart';
import 'data/prices.dart';
import 'data/saver.dart';
import 'data/settings.dart';
import 'data/stations.dart';

/// Why a price is missing.
enum Missing { notReported, loading, noSignal }

/// Everything the screens share.
class AppState extends ChangeNotifier {
  AppState({required this.book, required this.source, required this.settings}) {
    saver.addListener(_saving);
  }

  final StationBook book;
  final PriceSource source;
  final Settings settings;

  /// Middle of Metro Manila, until the phone says where it is.
  static const manila = Spot(14.6091, 121.0223);
  static const _reach = 12000.0;

  /// Every new position, for the blue dot on the map.
  final fix = ValueNotifier<Position?>(null);

  /// Where the driver is, in steps of [_step] meters: the list and the prices hang on it.
  Spot? me;
  static double get _step => saver.value ? 50 : 25;
  bool locationAllowed = false;

  /// False until the phone has said whether location is allowed.
  bool locationKnown = false;

  /// Around which the list and map prices are shown.
  Spot center = manila;
  PriceMap prices = {};
  Set<String> mine = {};
  bool loading = false, failed = false;

  /// Which areas have been loaded, for which fuel. Only the chosen fuel is
  /// loaded, so a missing price may simply not have been asked for.
  final _areas = <(Fuel, Spot, DateTime)>[];

  /// Stations whose whole board was loaded, and whether that worked.
  final _boards = <String, bool>{};
  final _reported = <(String, Fuel), DateTime>{};
  bool _again = false;
  StreamSubscription<Position>? _watch;

  Fuel get fuel => settings.fuel;

  void setFuel(Fuel f) {
    settings.fuel = f;
    notifyListeners();
    _fill();
  }

  /// Loads what is missing for the chosen fuel, around the driver and on the map.
  Future<void> _fill() async {
    if (me case final me?) await refresh(around: me, onlyIfStale: true);
    await refresh(onlyIfStale: true);
  }

  /// After changing [settings] directly.
  void changed() => notifyListeners();

  Price? priceAt(Station s, Fuel f) => prices[s.id]?[f];

  /// True when every price of [f] within [meters] of [spot] has been loaded.
  bool covers(Fuel f, Spot spot, double meters) => _areas.any((a) => a.$1 == f && a.$2.to(spot) + meters <= _reach);

  /// What it means that [priceAt] has no answer.
  Missing missing(Station s, Fuel f) => _boards[s.id] == true || covers(f, s.spot, 0)
      ? Missing.notReported
      : _boards[s.id] == false
      ? Missing.noSignal
      : Missing.loading;

  /// No answer yet about the chosen fuel here, so "nobody has logged it" would be a guess.
  bool get waiting => loading || (!failed && !covers(fuel, me ?? center, 0));

  double metersTo(Station s) => (me ?? center).to(s.spot);
  bool isMine(Station s, Fuel f, double price) => MyReports.has(mine, s.id, f, price);

  Purchase purchase(Price p) => Purchase.of(price: p.price, tank: settings.tank, left: settings.left, budget: settings.budget);

  /// Nearby offers, looking further out where stations are sparse.
  List<Offer> get nearby {
    final now = DateTime.now(), from = me ?? center;
    var list = <Offer>[];
    for (final m in const [3000.0, 6000.0, _reach]) {
      list = offersNear(book, prices, fuel, from, m, now);
      if (list.length >= 6) break;
    }
    return list;
  }

  /// Follows the phone while the app is open. Asks for permission only if [ask].
  Future<bool> locate({bool ask = false}) async {
    try {
      var allowed = await Geolocator.checkPermission();
      if (ask && allowed == LocationPermission.denied) allowed = await Geolocator.requestPermission();
      if (ask && allowed == LocationPermission.deniedForever) await Geolocator.openAppSettings();
      locationAllowed = allowed == LocationPermission.whileInUse || allowed == LocationPermission.always;
      if (locationAllowed && ask && !await Geolocator.isLocationServiceEnabled()) await Geolocator.openLocationSettings();
    } catch (_) {
      locationAllowed = false;
    }
    locationKnown = true;
    if (locationAllowed && _watch == null) {
      _watch = Geolocator.getPositionStream(
        locationSettings: _pace,
      ).listen(_moved, onError: (_) => _stopWatching());
      final last = await Geolocator.getLastKnownPosition().catchError((_) => null);
      if (last != null && me == null) _moved(last);
    }
    notifyListeners();
    return locationAllowed;
  }

  /// Android asks by the clock, also at a standstill: the dot turns grey after half a minute without news.
  static LocationSettings get _pace => defaultTargetPlatform == TargetPlatform.android
      ? AndroidSettings(accuracy: LocationAccuracy.high, intervalDuration: Duration(seconds: saver.value ? 15 : 2))
      : LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: saver.value ? 30 : 5);

  /// Ask for the position again, at the new pace.
  void _saving() {
    if (_watch == null) return;
    _stopWatching();
    unawaited(locate());
  }

  void _stopWatching() {
    _watch?.cancel();
    _watch = null;
  }

  void _moved(Position p) {
    fix.value = p;
    final at = Spot(p.latitude, p.longitude), first = me == null;
    if (!first && me!.to(at) < _step) return;
    me = at;
    if (first) center = me!;
    notifyListeners();
    refresh(around: me, onlyIfStale: true);
  }

  /// Stop using GPS while the app is not on screen. Riding alerts have their own.
  void pause() => _stopWatching();

  Future<void> resume() async {
    await locate();
    await refresh(onlyIfStale: true);
  }

  Future<void> refresh({Spot? around, bool onlyIfStale = false}) async {
    if (loading) {
      _again = true; // the fuel or the place may have changed meanwhile
      return;
    }
    final spot = around ?? center, f = fuel, began = DateTime.now();
    final fresh = _areas.any((a) => a.$1 == f && a.$2.to(spot) <= _reach / 3 && began.difference(a.$3) <= const Duration(minutes: 3));
    if (onlyIfStale && fresh) return;
    loading = true;
    notifyListeners();
    try {
      _merge(await source.near(spot, _reach, f), began);
      mine = await MyReports.thisWeek();
      _areas
        ..removeWhere((a) => a.$1 == f && a.$2.to(spot) <= _reach / 3)
        ..add((f, spot, began));
      failed = false;
    } catch (_) {
      failed = true; // keep showing the prices we have
    }
    loading = false;
    notifyListeners();
    if (_again) {
      _again = false;
      await _fill();
    }
  }

  /// Loads every fuel of one station, for its price board.
  Future<void> check(Station s) async {
    final began = DateTime.now();
    try {
      _merge({s.id: await source.at(s)}, began);
      _boards[s.id] = true;
    } catch (_) {
      _boards[s.id] ??= false;
    }
    notifyListeners();
  }

  /// A slow answer must not undo what this driver has reported since asking.
  void _merge(PriceMap found, DateTime began) => prices = {
    ...prices,
    for (final MapEntry(key: id, value: board) in found.entries)
      id: {
        ...?prices[id],
        for (final MapEntry(key: f, value: p) in board.entries)
          if (!(_reported[(id, f)]?.isAfter(began) ?? false)) f: p,
      },
  };

  Future<Outcome> report(Station s, Fuel f, double price) async {
    final (next, outcome) = await source.report(s, f, price, me);
    (prices[s.id] ??= {})[f] = next;
    _reported[(s.id, f)] = DateTime.now();
    mine = await MyReports.thisWeek();
    notifyListeners();
    return outcome;
  }

  /// Clears what this phone remembers, for a fresh start.
  Future<void> forget() {
    final done = settings.forget();
    prices = {};
    mine = {};
    _areas.clear();
    _boards.clear();
    _reported.clear();
    saver.always = false;
    notifyListeners();
    return done;
  }

  @override
  void dispose() {
    saver.removeListener(_saving);
    _stopWatching();
    fix.dispose();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
