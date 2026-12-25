import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'price_source.dart';
import 'prices.dart';
import 'stations.dart';

/// Prices shared by everyone, kept in a Supabase project (see server/).
///
/// Reading needs no account. The first report quietly creates an anonymous one,
/// which is how the server counts each phone once. Only the app itself reports,
/// never the riding service, so the two cannot spoil each other's sign-in.
class ServerPrices implements PriceSource {
  ServerPrices(this.url, this.key, {http.Client? client}) : _http = client ?? http.Client();

  final Uri url;
  final String key;
  final http.Client _http;

  static const _patience = Duration(seconds: 12);

  @override
  bool get isSample => false;

  Uri _at(String path, [Map<String, dynamic>? query]) => url.replace(path: '${url.path.replaceFirst(RegExp(r'/$'), '')}/$path', queryParameters: query);

  /// The public key goes in `apikey` only. Supabase's publishable keys are not
  /// sign-in tokens, so they must not be sent as one.
  Map<String, String> _headers([String? token]) => {'apikey': key, if (token != null) 'Authorization': 'Bearer $token', 'Content-Type': 'application/json'};

  Future<List<dynamic>> _read(String table, Map<String, dynamic> query) async {
    final r = await _http.get(_at('rest/v1/$table', query), headers: _headers()).timeout(_patience);
    if (r.statusCode != 200) throw http.ClientException('Prices answered ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes)) as List;
  }

  static DateTime _time(Object? v) => DateTime.parse(v! as String).toLocal();

  static Price _price(Map<String, dynamic> j) => Price(
    price: (j['price'] as num).toDouble(),
    drivers: j['drivers'] as int,
    at: _time(j['last_at']),
    since: _time(j['since']),
    waiting: j['waiting_price'] == null ? null : Waiting((j['waiting_price'] as num).toDouble(), j['waiting_drivers'] as int, _time(j['waiting_at'])),
  );

  static const _columns = 'station_id,fuel,price,drivers,since,last_at,waiting_price,waiting_drivers,waiting_at';

  /// Supabase answers with this many rows at most.
  static const _page = 1000;

  /// Older reports than this are not worth showing.
  static String get _recent => 'gte.${DateTime.now().toUtc().subtract(const Duration(days: 45)).toIso8601String()}';

  @override
  Future<PriceMap> near(Spot center, double meters, Fuel fuel) async {
    final dLat = meters / 111320, dLon = dLat / math.cos(center.lat * math.pi / 180);
    // Ask for whole map squares of about 5 km, so the server never learns where
    // exactly someone is just from looking up prices.
    String low(double v) => ((v / .05).floor() * .05).toStringAsFixed(2);
    String high(double v) => ((v / .05).ceil() * .05).toStringAsFixed(2);
    final area = {
      'select': _columns,
      'fuel': 'eq.${fuel.index}',
      'lat': ['gte.${low(center.lat - dLat)}', 'lte.${high(center.lat + dLat)}'],
      'lon': ['gte.${low(center.lon - dLon)}', 'lte.${high(center.lon + dLon)}'],
      'last_at': _recent,
      'order': 'station_id',
      'limit': '$_page',
    };
    // Metro Manila has more stations than fit in one answer. Go on after the
    // last one received, or the cheapest could be among those left out.
    final out = <String, Map<Fuel, Price>>{};
    String? last;
    while (true) {
      final rows = await _read('current_prices', {...area, if (last != null) 'station_id': 'gt.$last'});
      for (final Map<String, dynamic> j in rows.cast()) {
        out[last = j['station_id'] as String] = {fuel: _price(j)};
      }
      if (rows.length < _page) return out;
    }
  }

  @override
  Future<Map<Fuel, Price>> at(Station station) async {
    final rows = await _read('current_prices', {'select': _columns, 'station_id': 'eq.${station.id}', 'last_at': _recent});
    return {
      for (final Map<String, dynamic> j in rows.cast())
        if (j['fuel'] as int < Fuel.values.length) Fuel.values[j['fuel'] as int]: _price(j),
    };
  }

  @override
  Future<List<PastPrice>> history(Station station, Fuel fuel) async {
    final rows = await _read('price_history', {'station_id': 'eq.${station.id}', 'fuel': 'eq.${fuel.index}', 'order': 'last_at.desc', 'limit': '4'});
    return [
      for (final Map<String, dynamic> j in rows.cast())
        PastPrice((j['price'] as num).toDouble(), j['drivers'] as int, _time(j['since']), _time(j['last_at'])),
    ];
  }

  @override
  Future<(Price, Outcome)> report(Station station, Fuel fuel, double price, Spot? from) async {
    if (from == null) throw const ReportProblem('Turn on location to report. It shows you are at the station.');
    try {
      var r = await _send(station, fuel, price, from, await _token());
      if (r.statusCode == 401) r = await _send(station, fuel, price, from, await _token(fresh: true));
      final body = jsonDecode(utf8.decode(r.bodyBytes));
      if (r.statusCode != 200) throw ReportProblem(_explain(body is Map ? '${body['message']}' : ''));
      final outcome = Outcome.values.byName((body as Map)['outcome'] as String);
      await MyReports.add(station.id, fuel, price, instead: outcome == Outcome.corrected);
      return (_price(Map<String, dynamic>.from(body)), outcome);
    } on ReportProblem {
      rethrow;
    } catch (_) {
      throw const ReportProblem('Not sent. Check your signal and try again.');
    }
  }

  Future<http.Response> _send(Station s, Fuel f, double price, Spot from, String token) => _http
      .post(
        _at('rest/v1/rpc/report_price'),
        headers: _headers(token),
        body: jsonEncode({'p_station': s.id, 'p_fuel': f.index, 'p_price': price, 'p_lat': from.lat, 'p_lon': from.lon}),
      )
      .timeout(_patience);

  static String _explain(String code) => switch (code) {
    'too_far' => 'You are too far from this station to report its price.',
    'bad_price' => 'That price looks wrong. Check the number and the fuel.',
    'slow_down' => 'That is a lot of reports. Try again in an hour.',
    'unknown_station' => 'This station is not on the server yet. Update the app and try again.',
    _ => 'Not sent. Try again in a minute.',
  };

  /// This phone's sign-in, created or renewed when needed.
  Future<String> _token({bool fresh = false}) async {
    final store = await SharedPreferences.getInstance();
    final access = store.getString('auth.access'), refresh = store.getString('auth.refresh');
    final goodFor = (store.getInt('auth.expires') ?? 0) - DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (!fresh && access != null && goodFor > 60) return access;

    http.Response? r;
    if (refresh != null) {
      r = await _http
          .post(_at('auth/v1/token', {'grant_type': 'refresh_token'}), headers: _headers(), body: jsonEncode({'refresh_token': refresh}))
          .timeout(_patience);
      // Only a refused sign-in is replaced. A server hiccup must not turn one phone into two drivers.
      if (r.statusCode >= 500) throw http.ClientException('Sign-in answered ${r.statusCode}');
    }
    if (r == null || r.statusCode != 200) {
      r = await _http.post(_at('auth/v1/signup'), headers: _headers(), body: '{}').timeout(_patience);
    }
    if (r.statusCode == 429) throw const ReportProblem('Many new drivers are joining right now. Try again in a few minutes.');
    if (r.statusCode != 200) throw http.ClientException('Sign-in answered ${r.statusCode}');
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    await store.setString('auth.access', j['access_token'] as String);
    await store.setString('auth.refresh', j['refresh_token'] as String);
    await store.setInt('auth.expires', DateTime.now().millisecondsSinceEpoch ~/ 1000 + (j['expires_in'] as int));
    return j['access_token'] as String;
  }
}
