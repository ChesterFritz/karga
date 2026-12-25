import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';

import '../data/price_source.dart';
import '../data/prices.dart';
import '../data/saver.dart';
import '../data/settings.dart';
import '../data/stations.dart';
import '../ui/words.dart';
import 'ride_watcher.dart';

/// What the riding screen and the ongoing notification show.
class RideStatus {
  const RideStatus({this.stationId, this.meters = 0, this.price = 0, this.drivers = 0, this.found = false, this.offline = false});
  final String? stationId;
  final double meters, price;
  final int drivers;

  /// The phone has a position.
  final bool found;
  final bool offline;

  Map<String, Object?> toJson() => {'id': stationId, 'm': meters, 'p': price, 'd': drivers, 'found': found, 'offline': offline};

  factory RideStatus.fromJson(Map<Object?, Object?> j) => RideStatus(
    stationId: j['id'] as String?,
    meters: (j['m'] as num).toDouble(),
    price: (j['p'] as num).toDouble(),
    drivers: j['d'] as int,
    found: j['found'] as bool,
    offline: j['offline'] as bool,
  );
}

final notifications = FlutterLocalNotificationsPlugin();

const notificationSettings = InitializationSettings(
  android: AndroidInitializationSettings('ic_stat_karga'),
  iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
);

const directionsAction = 'directions';

/// Watches the road while riding: follows the position, keeps prices fresh and
/// alerts near the cheapest station. Runs inside the Android riding service, or
/// inside the app on iPhone, where background location keeps it going.
class RideEngine {
  RideEngine({required this.onStatus, this.source, this.book});

  /// Only given by tests.
  final PriceSource? source;
  final StationBook? book;

  final void Function(RideStatus status, StationBook book) onStatus;

  late StationBook _book;
  late PriceSource _source;
  late Settings _settings;
  late RideWatcher _watcher;
  StreamSubscription<Position>? _positions;
  PriceMap _prices = {};
  Spot? _here, _fetchedAt;
  Fuel? _fetchedFuel;
  DateTime _fetchedWhen = DateTime(2000);
  bool _fetching = false, _offline = false, _running = false;
  Offer? _best;

  /// While saving battery, the position is asked for less often while
  /// the cheapest station is far. Near it the pace is as ever, so alerts are on time.
  bool _slow = false;

  Future<void> start() async {
    _book = book ?? await StationBook.load();
    _source = source ?? PriceSource.create(_book);
    _settings = await Settings.load();
    _watcher = RideWatcher(alertMeters: _settings.alertMeters);
    saver.always = _settings.saveBattery;
    onStatus(const RideStatus(), _book);
    await saver.watch();
    saver.addListener(_pace);
    _running = true;
    _slow = saver.value;
    _listen();
  }

  void _pace() {
    final slow = saver.value && _watcher.canWait(_best, waiting: _slow);
    if (!_running || slow == _slow) return;
    _slow = slow;
    _listen();
  }

  Future<void> _listen() async {
    final old = _positions;
    _positions = null;
    await old?.cancel();
    // Until the old stream has really ended, the plugin hands it out again, at the old pace.
    await Future<void>.delayed(Duration.zero);
    if (!_running || _positions != null) return;
    _positions = Geolocator.getPositionStream(
      locationSettings: Platform.isAndroid
          ? AndroidSettings(accuracy: LocationAccuracy.high, distanceFilter: _slow ? 50 : 20, intervalDuration: Duration(seconds: _slow ? 20 : 6))
          : AppleSettings(
              accuracy: LocationAccuracy.best,
              distanceFilter: _slow ? 50 : 20,
              activityType: ActivityType.automotiveNavigation,
              allowBackgroundLocationUpdates: true,
              showBackgroundLocationIndicator: true,
            ),
    ).listen((p) => _moved(Spot(p.latitude, p.longitude)), onError: (_) {
      // Location was switched off. Keep trying; tick() starts it again.
      _positions?.cancel();
      _positions = null;
      _here = null;
      onStatus(const RideStatus(), _book);
    });
  }

  /// Called now and then so prices stay fresh even when standing still.
  Future<void> tick() async {
    unawaited(saver.read());
    if (_positions == null) await _listen();
    if (_here case final here?) await _refresh(here);
  }

  /// The rider changed fuel, alert distance or battery choice, or reported a price.
  Future<void> reload() async {
    _settings = await Settings.load();
    _watcher.alertMeters = _settings.alertMeters;
    saver.always = _settings.saveBattery;
    _fetchedWhen = DateTime(2000);
    if (_here case final here?) {
      await _refresh(here);
      _update(here);
    }
  }

  Future<void> stop() async {
    _running = false;
    saver.removeListener(_pace);
    await _positions?.cancel();
    _positions = null;
  }

  Future<void> _moved(Spot here) async {
    _here = here;
    if (_prices.isEmpty) await _refresh(here);
    _update(here);
    unawaited(_refresh(here));
  }

  Future<void> _refresh(Spot here) async {
    final age = DateTime.now().difference(_fetchedWhen);
    final fuel = _settings.fuel;
    final due = _offline || _fetchedFuel != fuel || age > Duration(minutes: saver.value ? 15 : 8) || _fetchedAt!.to(here) > 3000;
    // Without a signal, try again in half a minute rather than at every step.
    if (_fetching || !due || (_offline && age < const Duration(seconds: 30))) return;
    _fetching = true;
    _fetchedWhen = DateTime.now();
    try {
      _prices = await _source.near(here, 9000, fuel);
      _fetchedAt = here;
      _fetchedFuel = fuel;
      _offline = false;
    } catch (_) {
      _offline = true; // old prices are better than none
    }
    _fetching = false;
    // The rider picked another fuel while this one was loading.
    if (_settings.fuel != fuel) {
      await _refresh(here);
      _update(here);
    }
  }

  void _update(Spot here) {
    final u = _watcher.moved(here, _book, _prices, _settings.fuel, DateTime.now());
    final c = _best = u.cheapest;
    _pace();
    onStatus(
      c == null
          ? RideStatus(found: true, offline: _offline)
          : RideStatus(stationId: c.station.id, meters: c.meters, price: c.price.price, drivers: c.price.drivers, found: true, offline: _offline),
      _book,
    );
    if (u.alert && c != null) unawaited(_alert(c));
  }

  Future<void> _alert(Offer o) {
    final buy = Purchase.of(price: o.price.price, tank: _settings.tank, left: _settings.left, budget: _settings.budget);
    final gets = _settings.budget == null || buy.overflows ? 'Full tank ₱${pesos(buy.pesos)}' : '₱${pesos(buy.pesos)} gets ${liters(buy.liters)}';
    return notifications.show(
      id: 2,
      title: 'Cheapest gas in ${distance(o.meters)}: ₱${o.price.price.toStringAsFixed(2)}',
      body: '${_source.isSample ? 'Sample price, not real. ' : ''}${o.station.title}. $gets. ${drivers(o.price.drivers)}, ${day(o.price.at, DateTime.now())}.',
      payload: o.station.id,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'cheap_nearby',
          'Cheapest gas nearby',
          channelDescription: 'Sounds when you get close to the cheapest station while riding.',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.recommendation,
          // Its own group, so Android does not fold it into the ongoing notification.
          groupKey: 'ph.karga.app.CHEAP',
          visibility: NotificationVisibility.public,
          color: const Color(0xFF00414C),
          // Long enough to feel through a jacket pocket.
          vibrationPattern: Int64List.fromList([0, 500, 200, 500, 200, 900]),
          timeoutAfter: const Duration(minutes: 10).inMilliseconds,
          actions: const [AndroidNotificationAction(directionsAction, 'Directions', showsUserInterface: true)],
        ),
        iOS: const DarwinNotificationDetails(interruptionLevel: InterruptionLevel.timeSensitive, sound: 'default'),
      ),
    );
  }
}
