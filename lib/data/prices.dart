import 'dart:math' as math;

import 'stations.dart';

/// The order is stored on the server as a number. Only ever add to the end.
enum Fuel {
  regular('Regular 91'),
  premium('Premium 95'),
  premium97('Premium 97'),
  diesel('Diesel'),
  premiumDiesel('Premium diesel');

  const Fuel(this.label);
  final String label;
}

/// A different price somebody saw, waiting for a second driver to agree.
class Waiting {
  const Waiting(this.price, this.drivers, this.at);
  final double price;
  final int drivers;
  final DateTime at;
}

class PastPrice {
  const PastPrice(this.price, this.drivers, this.from, this.to);
  final double price;
  final int drivers;
  final DateTime from, to;
}

class Price {
  const Price({required this.price, required this.drivers, required this.at, required this.since, this.waiting});

  final double price;

  /// How many different drivers reported this price.
  final int drivers;

  /// The latest report, and the first one of this price.
  final DateTime at, since;
  final Waiting? waiting;
}

/// All known prices: station id, then fuel.
typedef PriceMap = Map<String, Map<Fuel, Price>>;

bool samePrice(double a, double b) => (a - b).abs() < 0.005;

/// Pump prices in the Philippines change on Tuesday mornings, so that is when a
/// report stops being trustworthy. Tuesday 6 AM in Manila is Monday 22:00 UTC.
DateTime lastPriceChange(DateTime now) {
  final manila = now.toUtc().add(const Duration(hours: 8));
  var tuesday = DateTime.utc(manila.year, manila.month, manila.day - (manila.weekday - DateTime.tuesday) % 7, 6);
  if (tuesday.isAfter(manila)) tuesday = DateTime.utc(tuesday.year, tuesday.month, tuesday.day - 7, 6);
  return tuesday.subtract(const Duration(hours: 8));
}

extension PriceAge on Price {
  bool isOld(DateTime now) => at.isBefore(lastPriceChange(now));
}

/// Font weight for a price: thin for one driver, heaviest from twenty.
double weightFor(int drivers) => 400 + 550 * math.min(1, math.log(math.max(1, drivers)) / math.log(20));

enum Outcome {
  /// Agreed with the price already shown.
  backed,

  /// First report of this fuel here since prices changed.
  first,

  /// The second driver to see a new price, which now replaces the old one.
  replaced,

  /// Fixed a price that only this driver had reported.
  corrected,

  /// Saw a different price. It waits for another driver.
  waiting,
}

/// What one driver's report does to a price. The server applies the same rules
/// in server/schema.sql; keep the two in step. [again] means this driver has
/// already reported this same price here this week, so they are not counted twice.
/// [alone] means the shown price comes from this driver only, so they may fix it.
(Price, Outcome) applyReport(Price? shown, double price, DateTime now, {bool again = false, bool alone = false}) {
  if (shown == null || shown.isOld(now)) {
    return (Price(price: price, drivers: 1, at: now, since: now), Outcome.first);
  }
  if (samePrice(shown.price, price)) {
    return (
      Price(price: shown.price, drivers: shown.drivers + (again ? 0 : 1), at: now, since: shown.since, waiting: shown.waiting),
      Outcome.backed,
    );
  }
  final w = shown.waiting;
  if (w != null && samePrice(w.price, price)) {
    if (again) return (shown, Outcome.waiting);
    return (Price(price: price, drivers: w.drivers + 1, at: now, since: w.at), Outcome.replaced);
  }
  if (alone) return (Price(price: price, drivers: 1, at: now, since: shown.since, waiting: w), Outcome.corrected);
  return (
    Price(price: shown.price, drivers: shown.drivers, at: shown.at, since: shown.since, waiting: Waiting(price, 1, now)),
    Outcome.waiting,
  );
}

/// One station's price for the fuel in question.
class Offer {
  const Offer(this.station, this.price, this.meters);
  final Station station;
  final Price price;
  final double meters;
}

/// Offers near [from], cheapest first, outdated ones after all current ones.
List<Offer> offersNear(StationBook book, PriceMap prices, Fuel fuel, Spot from, double meters, DateTime now) {
  final list = <Offer>[
    for (final s in book.near(from, meters))
      if (prices[s.id]?[fuel] case final p?) Offer(s, p, from.to(s.spot)),
  ];
  list.sort((a, b) {
    final age = (a.price.isOld(now) ? 1 : 0) - (b.price.isOld(now) ? 1 : 0);
    if (age != 0) return age;
    final money = a.price.price.compareTo(b.price.price);
    return money != 0 ? money : a.meters.compareTo(b.meters);
  });
  return list;
}

/// The cheapest offer worth sending someone to: reported since prices last
/// changed, and not one lone report far below everyone else, which is more
/// likely a typo or a prank than a bargain.
Offer? cheapestOf(List<Offer> offers, DateTime now) {
  final current = [for (final o in offers) if (!o.price.isOld(now)) o];
  if (current.isEmpty) return null;
  final sorted = [for (final o in current) o.price.price]..sort();
  final middle = sorted[sorted.length ~/ 2];
  current.sort((a, b) {
    final money = a.price.price.compareTo(b.price.price);
    return money != 0 ? money : a.meters.compareTo(b.meters);
  });
  for (final o in current) {
    if (o.price.drivers > 1 || o.price.price > middle - 5) return o;
  }
  return null;
}
