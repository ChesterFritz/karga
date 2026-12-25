import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:karga/data/price_source.dart';
import 'package:karga/data/prices.dart';
import 'package:karga/data/server_prices.dart';
import 'package:karga/data/stations.dart';
import 'package:shared_preferences/shared_preferences.dart';

const station = Station(index: 0, id: 'n1', brand: 'Shell', place: '', spot: Spot(14.65, 121.02));
final row = {
  'station_id': 'n1', 'fuel': 1, 'price': 64.9, 'drivers': 2, 'since': '2026-12-25T01:00:00+00:00', 'last_at': '2026-12-25T02:00:00+00:00',
  'waiting_price': null, 'waiting_drivers': null, 'waiting_at': null,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late List<http.Request> sent;
  ServerPrices server(http.Response Function(http.Request) answer) {
    sent = [];
    return ServerPrices(Uri.parse('https://x.example'), 'public', client: MockClient((r) async {
      sent.add(r);
      return answer(r);
    }));
  }

  http.Response json(Object body, [int code = 200]) => http.Response(jsonEncode(body), code, headers: {'content-type': 'application/json'});
  http.Response signIn(String token) => json({'access_token': token, 'refresh_token': 'r-$token', 'expires_in': 3600});

  test('reads the area around a spot without signing in', () async {
    final p = await server((_) => json([row])).near(const Spot(14.65, 121.02), 5000, Fuel.premium);
    expect(p['n1']![Fuel.premium]!.price, 64.9);
    expect(sent, hasLength(1));
    // Whole 0.05 degree squares, not the exact spot.
    expect(sent.single.url.queryParametersAll['lat'], ['gte.14.60', 'lte.14.70']);
    expect(sent.single.url.queryParametersAll['lon'], ['gte.120.95', 'lte.121.10']);
    // Only the fuel this driver uses.
    expect(sent.single.url.queryParameters['fuel'], 'eq.1');
    expect(sent.single.headers['apikey'], 'public');
    expect(sent.single.headers.containsKey('Authorization'), isFalse);
  });

  test('goes on until every station of a busy area is loaded', () async {
    final ids = [for (var i = 0; i < 2300; i++) 'n${10000 + i}'];
    final p = await server((r) {
      final after = r.url.queryParameters['station_id']?.replaceFirst('gt.', '') ?? '';
      return json([for (final id in ids.where((id) => id.compareTo(after) > 0).take(1000)) {...row, 'station_id': id}]);
    }).near(const Spot(14.65, 121.02), 5000, Fuel.premium);
    expect(p.keys, ids);
    expect(sent, hasLength(3));
  });

  test('half a busy area is not passed off as all of it', () async {
    final s = server((r) => r.url.queryParameters.containsKey('station_id')
        ? http.Response('down', 503)
        : json([for (var i = 0; i < 1000; i++) {...row, 'station_id': 'n${10000 + i}'}]));
    await expectLater(s.near(const Spot(14.65, 121.02), 5000, Fuel.premium), throwsA(isA<http.ClientException>()));
  });

  test('reads all fuels of one station', () async {
    final p = await server((_) => json([row, {...row, 'fuel': 3, 'price': 58.1}])).at(station);
    expect((p[Fuel.premium]!.price, p[Fuel.diesel]!.price, p.length), (64.9, 58.1, 2));
    expect(sent.single.url.queryParameters['station_id'], 'eq.n1');
  });

  test('signs in once, then reuses it', () async {
    final s = server((r) => r.url.path.contains('signup') ? signIn('a') : json({...row, 'outcome': 'backed'}));
    expect((await s.report(station, Fuel.premium, 64.9, station.spot)).$2, Outcome.backed);
    await s.report(station, Fuel.diesel, 70, station.spot);
    expect(sent.map((r) => r.url.path), ['/auth/v1/signup', '/rest/v1/rpc/report_price', '/rest/v1/rpc/report_price']);
    expect(sent.last.headers['Authorization'], 'Bearer a');
    expect(MyReports.has(await MyReports.thisWeek(), 'n1', Fuel.premium, 64.9), isTrue);
  });

  test('renews an expired sign-in instead of becoming a new driver', () async {
    SharedPreferences.setMockInitialValues({'auth.access': 'old', 'auth.refresh': 'r-old', 'auth.expires': 1});
    final s = server((r) => r.url.path.contains('token') ? signIn('new') : json({...row, 'outcome': 'first'}));
    await s.report(station, Fuel.premium, 64.9, station.spot);
    expect(sent.map((r) => r.url.path), ['/auth/v1/token', '/rest/v1/rpc/report_price']);
    expect(sent.last.headers['Authorization'], 'Bearer new');
  });

  test('a sign-in server hiccup does not create a second driver', () async {
    SharedPreferences.setMockInitialValues({'auth.access': 'old', 'auth.refresh': 'r-old', 'auth.expires': 1});
    final s = server((_) => http.Response('down', 503));
    await expectLater(s.report(station, Fuel.premium, 64.9, station.spot), throwsA(isA<ReportProblem>()));
    expect(sent.any((r) => r.url.path.contains('signup')), isFalse);
  });

  test('fixing a typo forgets the wrong price', () async {
    var outcome = 'first';
    final s = server((r) => r.url.path.contains('signup') ? signIn('a') : json({...row, 'outcome': outcome}));
    await s.report(station, Fuel.diesel, 70, station.spot);
    await s.report(station, Fuel.premium, 69.4, station.spot);
    outcome = 'corrected';
    expect((await s.report(station, Fuel.premium, 64.9, station.spot)).$2, Outcome.corrected);
    final mine = await MyReports.thisWeek();
    bool said(Fuel f, double price) => MyReports.has(mine, station.id, f, price);
    expect((said(Fuel.premium, 69.4), said(Fuel.premium, 64.9), said(Fuel.diesel, 70)), (false, true, true));
  });

  test('a full sign-up queue is explained', () async {
    final s = server((r) => json({'message': 'over_request_rate_limit'}, 429));
    await expectLater(s.report(station, Fuel.premium, 64.9, station.spot), throwsA(isA<ReportProblem>().having((e) => e.message, 'message', contains('new drivers'))));
  });

  test('says why a report was refused, and does not mark it as sent', () async {
    final s = server((r) => r.url.path.contains('signup') ? signIn('a') : json({'message': 'too_far'}, 400));
    await expectLater(s.report(station, Fuel.premium, 64.9, station.spot), throwsA(isA<ReportProblem>().having((e) => e.message, 'message', contains('too far'))));
    expect(await MyReports.thisWeek(), isEmpty);
    await expectLater(s.report(station, Fuel.premium, 64.9, null), throwsA(isA<ReportProblem>()));
  });
}
