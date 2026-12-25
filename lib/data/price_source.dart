import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'prices.dart';
import 'server_prices.dart';
import 'stations.dart';

/// Where prices come from and where reports go.
abstract class PriceSource {
  /// True when the prices are made up, so screens can say so.
  bool get isSample;

  /// Every price of one fuel around a spot. Only the fuel the driver uses, to
  /// spare their data.
  Future<PriceMap> near(Spot center, double meters, Fuel fuel);

  /// One station's prices, all fuels.
  Future<Map<Fuel, Price>> at(Station station);

  Future<List<PastPrice>> history(Station station, Fuel fuel);

  /// Throws [ReportProblem] with a sentence to show when it cannot be sent.
  Future<(Price, Outcome)> report(Station station, Fuel fuel, double price, Spot? from);

  /// Prices come from the server given at build time. Without one, the app
  /// shows sample prices so it can be tried.
  static PriceSource create(StationBook book) {
    const url = String.fromEnvironment('KARGA_URL'), key = String.fromEnvironment('KARGA_KEY');
    return url.isEmpty ? SamplePrices(book) : ServerPrices(Uri.parse(url), key);
  }
}

class ReportProblem implements Exception {
  const ReportProblem(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Remembers this phone's own reports, so a price can say "You reported this".
class MyReports {
  static const _key = 'myReports';

  static String _tag(String station, Fuel fuel, double price) => '$station|${fuel.index}|${price.toStringAsFixed(2)}';

  static Future<Map<String, int>> _read() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    return raw == null ? {} : Map<String, int>.from(jsonDecode(raw) as Map);
  }

  static Future<Set<String>> thisWeek() async {
    final start = lastPriceChange(DateTime.now()).millisecondsSinceEpoch;
    return {for (final e in (await _read()).entries) if (e.value >= start) e.key};
  }

  static bool has(Set<String> mine, String station, Fuel fuel, double price) => mine.contains(_tag(station, fuel, price));

  /// [instead] forgets this phone's earlier reports of that fuel, after a mistake.
  static Future<void> add(String station, Fuel fuel, double price, {bool instead = false}) async {
    final start = lastPriceChange(DateTime.now()).millisecondsSinceEpoch;
    final all = await _read()..removeWhere((tag, at) => at < start || (instead && tag.startsWith('$station|${fuel.index}|')));
    all[_tag(station, fuel, price)] = DateTime.now().millisecondsSinceEpoch;
    await (await SharedPreferences.getInstance()).setString(_key, jsonEncode(all));
  }
}

/// Made-up prices for trying the app without a server. They are the same every
/// time for a given station and week, and reports are kept on this phone.
class SamplePrices implements PriceSource {
  SamplePrices(this.book, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final StationBook book;
  final DateTime Function() _clock;

  static const _base = [63.4, 65.6, 71.2, 76.4, 82.1];
  static const _lift = {'Shell': 2.6, 'Petron': 1.9, 'Caltex': 2.2, 'SEAOIL': .6, 'Phoenix': .5, 'PTT': .7, 'Unioil': -.8, 'Cleanfuel': -1.6};
  static const _key = 'sampleReports';

  @override
  bool get isSample => true;

  static int _hash(String s) => s.codeUnits.fold(7, (h, c) => (h * 31 + c) & 0x7fffffff);

  Map<Fuel, Price> _madeUp(Station s, DateTime now) {
    final r = math.Random(_hash(s.id)), week = lastPriceChange(now).toLocal();
    final lift = (_lift[s.brand] ?? -1.1) + r.nextDouble() * 1.4 - .7, quiet = r.nextDouble() < .14;
    final out = <Fuel, Price>{};
    for (final f in Fuel.values) {
      final luck = r.nextDouble(), crowd = r.nextDouble(), ago = r.nextDouble(), cents = r.nextDouble();
      if (quiet || luck < .1) continue;
      final price = ((_base[f.index] + lift + cents * .5) * 20).roundToDouble() / 20;
      final since = now.difference(week);
      final at = luck < .24 ? week.subtract(Duration(hours: 20 + (ago * 90).round())) : now.subtract(since * (ago * ago * .95));
      out[f] = Price(price: price, drivers: math.max(1, (crowd * crowd * 22).round()), at: at, since: at.subtract(const Duration(hours: 5)));
    }
    return out;
  }

  Future<Map<String, dynamic>> _saved() async {
    final p = await SharedPreferences.getInstance();
    return Map<String, dynamic>.from(jsonDecode(p.getString(_key) ?? '{}') as Map);
  }

  static Map<String, dynamic> _toJson(Price p) => {
    'price': p.price, 'drivers': p.drivers, 'at': p.at.millisecondsSinceEpoch, 'since': p.since.millisecondsSinceEpoch,
    if (p.waiting case final w?) ...{'wPrice': w.price, 'wDrivers': w.drivers, 'wAt': w.at.millisecondsSinceEpoch},
  };

  static Price _fromJson(Map<String, dynamic> j) => Price(
    price: (j['price'] as num).toDouble(),
    drivers: j['drivers'] as int,
    at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
    since: DateTime.fromMillisecondsSinceEpoch(j['since'] as int),
    waiting: j['wPrice'] == null
        ? null
        : Waiting((j['wPrice'] as num).toDouble(), j['wDrivers'] as int, DateTime.fromMillisecondsSinceEpoch(j['wAt'] as int)),
  );

  Map<Fuel, Price> _pricesAt(Station s, Map<String, dynamic> saved, DateTime now) {
    final out = _madeUp(s, now);
    for (final f in Fuel.values) {
      if (saved['${s.id}|${f.index}'] case final Map j) out[f] = _fromJson(Map<String, dynamic>.from(j));
    }
    return out;
  }

  @override
  Future<PriceMap> near(Spot center, double meters, Fuel fuel) async {
    final saved = await _saved(), now = _clock();
    return {
      for (final s in book.near(center, meters))
        if (_pricesAt(s, saved, now)[fuel] case final p?) s.id: {fuel: p},
    };
  }

  @override
  Future<Map<Fuel, Price>> at(Station station) async => _pricesAt(station, await _saved(), _clock());

  @override
  Future<List<PastPrice>> history(Station station, Fuel fuel) async {
    final now = _clock(), p = _madeUp(station, now)[fuel];
    if (p == null) return const [];
    final r = math.Random(_hash(station.id) + fuel.index);
    final week = lastPriceChange(now).toLocal().subtract(Duration(days: p.isOld(now) ? 7 : 0));
    return [
      for (var i = 1; i <= 2; i++)
        PastPrice(p.price + const [.4, 1.15][i - 1], 2 + r.nextInt(24), week.subtract(Duration(days: 7 * i)), week.subtract(Duration(days: 7 * i - 6))),
    ];
  }

  @override
  Future<(Price, Outcome)> report(Station station, Fuel fuel, double price, Spot? from) async {
    final saved = await _saved(), now = _clock();
    final mine = await MyReports.thisWeek(), shown = _pricesAt(station, saved, now)[fuel];
    final (next, outcome) = applyReport(
      shown,
      price,
      now,
      again: MyReports.has(mine, station.id, fuel, price),
      alone: shown != null && shown.drivers == 1 && MyReports.has(mine, station.id, fuel, shown.price),
    );
    saved['${station.id}|${fuel.index}'] = _toJson(next);
    await (await SharedPreferences.getInstance()).setString(_key, jsonEncode(saved));
    await MyReports.add(station.id, fuel, price, instead: outcome == Outcome.corrected);
    return (next, outcome);
  }
}
