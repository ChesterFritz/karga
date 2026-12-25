import '../data/prices.dart';
import '../data/stations.dart';

/// What the rider should know after one new position.
class RideUpdate {
  const RideUpdate(this.cheapest, {this.alert = false});
  final Offer? cheapest;

  /// Make a sound: the rider is getting close to the cheapest station.
  final bool alert;
}

/// Decides when a rider hears about a cheap station. Pure logic, no phone parts.
///
/// It stays quiet unless the rider is moving toward the station, waits
/// [pause] between alerts, and does not repeat a station within [memory]
/// unless its price drops.
class RideWatcher {
  RideWatcher({
    required this.alertMeters,
    this.searchMeters = 4000,
    this.pause = const Duration(minutes: 20),
    this.memory = const Duration(hours: 4),
  });

  int alertMeters;
  final double searchMeters;
  final Duration pause, memory;

  final _told = <String, (DateTime, double)>{};
  DateTime? _lastAlert;
  Spot? _before;

  /// Whether the next position can take a while: [best] is still well outside the
  /// alert distance. A little slack keeps [waiting] from switching back and forth.
  bool canWait(Offer? best, {bool waiting = false}) => best == null || best.meters > alertMeters + (waiting ? 700 : 900);

  RideUpdate moved(Spot here, StationBook book, PriceMap prices, Fuel fuel, DateTime now) {
    final before = _before;
    // Small wobbles of a parked phone are not movement.
    if (before == null || before.to(here) >= 15) _before = here;

    final offers = offersNear(book, prices, fuel, here, searchMeters, now);
    final best = cheapestOf(offers, now);
    if (best == null) return const RideUpdate(null);

    final others = offers.where((o) => !o.price.isOld(now)).length;
    final approaching = before != null && before.to(here) >= 15 && before.to(best.station.spot) > best.meters;
    final told = _told[best.station.id];
    final fresh = told == null || now.difference(told.$1) >= memory || best.price.price < told.$2 - 0.005;
    final rested = _lastAlert == null || now.difference(_lastAlert!) >= pause;

    final alert = others >= 2 && best.meters <= alertMeters && approaching && fresh && rested;
    if (alert) {
      _told[best.station.id] = (now, best.price.price);
      _lastAlert = now;
    }
    return RideUpdate(best, alert: alert);
  }
}
