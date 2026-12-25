import 'package:flutter_test/flutter_test.dart';
import 'package:karga/data/prices.dart';
import 'package:karga/data/settings.dart';
import 'package:karga/data/stations.dart';
import 'package:karga/ride/ride_watcher.dart';
import 'package:karga/ui/words.dart';

/// Manila time, whatever zone the tests run in.
DateTime manila(int month, int day, [int hour = 12, int minute = 0]) => DateTime.utc(2026, month, day, hour, minute).subtract(const Duration(hours: 8));

final now = manila(12, 25, 16, 40); // a Friday

Price price(double p, {int drivers = 3, DateTime? at, Waiting? waiting}) =>
    Price(price: p, drivers: drivers, at: at ?? manila(12, 25, 9), since: at ?? manila(12, 25, 9), waiting: waiting);

/// Stations on one straight road going north, [metres] from the start.
StationBook road(List<int> metres) => StationBook([
  for (final (i, m) in metres.indexed) Station(index: i, id: 's$i', brand: 'B$i', place: '', spot: Spot(14.6 + m / 111320, 121)),
]);
Spot at(num metres) => Spot(14.6 + metres / 111320, 121);

void main() {
  group('Tuesday price change', () {
    test('any day belongs to the last Tuesday 6 AM in Manila', () {
      expect(lastPriceChange(now), manila(12, 22, 6));
      expect(lastPriceChange(manila(12, 22, 5, 59)), manila(12, 15, 6));
      expect(lastPriceChange(manila(12, 22, 6)), manila(12, 22, 6));
      expect(lastPriceChange(manila(12, 28, 23)), manila(12, 22, 6));
      expect(lastPriceChange(DateTime.utc(2027, 1, 1)), manila(12, 29, 6));
    });
    test('a price from before it is old', () {
      expect(price(60, at: manila(12, 22, 5)).isOld(now), isTrue);
      expect(price(60, at: manila(12, 22, 7)).isOld(now), isFalse);
    });
  });

  // The same cases as server/test.sql.
  group('reports', () {
    test('the first one shows at once', () {
      final (p, o) = applyReport(null, 65.5, now);
      expect((p.price, p.drivers, o), (65.5, 1, Outcome.first));
    });
    test('agreeing adds one driver, but never the same one twice', () {
      expect(applyReport(price(65.5), 65.5, now).$1.drivers, 4);
      expect(applyReport(price(65.5), 65.5, now, again: true).$1.drivers, 3);
    });
    test('a lone new price waits and a second driver makes it the price', () {
      final (a, first) = applyReport(price(65.5), 64.9, now);
      expect((a.price, a.waiting!.price, first), (65.5, 64.9, Outcome.waiting));
      expect(applyReport(a, 64.9, now, again: true).$2, Outcome.waiting);
      final (b, second) = applyReport(a, 64.9, now);
      expect((b.price, b.drivers, b.waiting, second), (64.9, 2, null, Outcome.replaced));
    });
    test('a driver can fix a price only they reported', () {
      final (p, o) = applyReport(price(68.15, drivers: 1), 63.1, now, alone: true);
      expect((p.price, p.drivers, p.waiting, o), (63.1, 1, null, Outcome.corrected));
    });
    test('fixing a price keeps what others saw', () {
      final (a, _) = applyReport(price(68.15, drivers: 1), 62, now);
      final (b, _) = applyReport(a, 63.2, now, alone: true);
      expect((b.price, b.waiting!.price), (63.2, 62));
      final (c, o) = applyReport(b, 62, now);
      expect((c.price, c.drivers, o), (62, 2, Outcome.replaced));
    });
    test('an old price gives way to one report', () {
      final (p, o) = applyReport(price(65.5, drivers: 20, at: manila(12, 20)), 66.1, now);
      expect((p.price, p.drivers, o), (66.1, 1, Outcome.first));
    });
  });

  group('cheapest', () {
    final book = road([100, 200, 300, 400]);
    Offer? best(Map<String, Price> p) => cheapestOf(offersNear(book, {for (final e in p.entries) e.key: {Fuel.premium: e.value}}, Fuel.premium, at(0), 3000, now), now);

    test('old prices cannot win', () {
      expect(best({'s0': price(60, at: manila(12, 19)), 's1': price(64), 's2': price(65)})!.station.id, 's1');
    });
    test('one report far below the rest is not believed until someone agrees', () {
      expect(best({'s0': price(35, drivers: 1), 's1': price(64), 's2': price(65)})!.station.id, 's1');
      expect(best({'s0': price(35, drivers: 2), 's1': price(64), 's2': price(65)})!.station.id, 's0');
      expect(best({'s0': price(62, drivers: 1), 's1': price(64), 's2': price(65)})!.station.id, 's0');
    });
    test('a tie goes to the closer one', () => expect(best({'s2': price(64), 's1': price(64)})!.station.id, 's1'));
    test('nothing known', () => expect(best({}), isNull));
  });

  group('riding alerts', () {
    final book = road([2000, 2600]);
    final prices = {'s0': {Fuel.premium: price(62)}, 's1': {Fuel.premium: price(65)}};
    RideWatcher watcher([int m = 500]) => RideWatcher(alertMeters: m);

    /// Rides from [from] to [to] metres in 50 m steps and returns where alerts sounded.
    List<int> go(RideWatcher w, int from, int to, {PriceMap? p, DateTime? start}) {
      final out = <int>[], step = from < to ? 50 : -50;
      var t = start ?? now;
      for (var m = from; step > 0 ? m <= to : m >= to; m += step) {
        if (w.moved(at(m), book, p ?? prices, Fuel.premium, t).alert) out.add(m);
        t = t.add(const Duration(seconds: 5));
      }
      return out;
    }

    test('sounds once, on the way in', () => expect(go(watcher(), 0, 3000), [1500]));
    test('follows the chosen distance', () => expect(go(watcher(300), 0, 3000), [1700]));
    test('saving battery never makes an alert late', () {
      for (final reach in [300, 500, 1000]) {
        for (final kmh in [15, 40, 80, 100]) {
          final w = watcher(reach), speed = kmh / 3.6;
          var slow = true, slowSteps = 0, m = 0.0, t = now;
          double? told;
          while (told == null && m < 3400) {
            final u = w.moved(at(m.round()), book, prices, Fuel.premium, t);
            if (u.alert) told = u.cheapest!.meters;
            slow = w.canWait(u.cheapest, waiting: slow);
            final wait = slow ? 20 : 6;
            slowSteps += slow ? 1 : 0;
            m += speed * wait;
            t = t.add(Duration(seconds: wait));
          }
          // No later than one step at the full pace.
          expect(told, inInclusiveRange(reach - speed * 6 - 1, reach), reason: '$reach m at $kmh km/h');
          if (reach == 300) expect(slowSteps, greaterThan(0));
        }
      }
    });
    test('stays quiet when riding away', () => expect(go(watcher(), 2100, 3500), isEmpty));
    test('works from the other side', () => expect(go(watcher(), 4000, 1000), [2500]));
    test('ignores GPS wobble while parked', () {
      final w = watcher();
      for (var i = 0; i < 50; i++) {
        expect(w.moved(at(1700 + (i.isEven ? 0 : 9)), book, prices, Fuel.premium, now).alert, isFalse);
      }
    });
    test('does not nag about the same station, but tells you if it got cheaper', () {
      final w = watcher();
      expect(go(w, 0, 1900), [1500]);
      expect(go(w, 0, 1900, start: now.add(const Duration(hours: 1))), isEmpty);
      final cheaper = {...prices, 's0': {Fuel.premium: price(61)}};
      expect(go(w, 0, 1900, p: cheaper, start: now.add(const Duration(hours: 2))), [1500]);
    });
    test('tells you again after four hours', () {
      final w = watcher();
      go(w, 0, 1900);
      expect(go(w, 0, 1900, start: now.add(const Duration(hours: 5))), [1500]);
    });
    test('needs something to compare with', () => expect(go(watcher(), 0, 3000, p: {'s0': prices['s0']!}), isEmpty));
    test('catches fast riders who skip past the edge', () {
      final w = watcher();
      w.moved(at(1300), book, prices, Fuel.premium, now);
      expect(w.moved(at(1600), book, prices, Fuel.premium, now.add(const Duration(seconds: 15))).alert, isTrue);
    });
  });

  group('buying', () {
    test('full tank', () {
      final b = Purchase.of(price: 63.75, tank: 42, left: 10.5);
      expect((b.liters, b.pesos, b.overflows), (31.5, 2008.125, false));
    });
    test('₱100 in a motorcycle', () {
      final b = Purchase.of(price: 62.5, tank: 5.5, left: 1.5, budget: 100);
      expect(b.liters, closeTo(1.6, .001));
      expect(b.levelAfter, closeTo(3.1 / 5.5, .001));
      expect(b.overflows, isFalse);
    });
    test('₱500 does not fit in a motorcycle', () {
      final b = Purchase.of(price: 62.5, tank: 5.5, left: 1.5, budget: 500);
      expect((b.overflows, b.liters, b.pesos, b.levelAfter), (true, 4.0, 250.0, 1.0));
    });
    test('already full', () => expect(Purchase.of(price: 60, tank: 5.5, left: 5.5).pesos, 0));
  });

  test('words', () {
    final t = DateTime(2026, 12, 25, 16, 40);
    expect(moment(DateTime(2026, 12, 25, 0, 5), t), 'today 12:05 AM');
    expect(moment(DateTime(2026, 12, 24, 23, 59), t), 'yesterday 11:59 PM');
    expect(moment(DateTime(2026, 12, 22, 9), t), 'Dec 22');
    expect(moment(DateTime(2026, 12, 9, 9), t), 'Dec 9');
    expect(moment(t.subtract(const Duration(seconds: 20)), t), 'just now');
    expect(pesos(2008.4), '2,008');
    expect(pesos(765), '765');
    expect(pesos(1234567), '1,234,567');
    expect((liters(42), liters(5.5), liters(7.84)), ('42 L', '5.5 L', '7.8 L'));
    expect((distance(112), distance(1540), distance(12400)), ('110 m', '1.5 km', '12 km'));
  });
}
