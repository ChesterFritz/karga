import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

/// A point on the map.
class Spot {
  const Spot(this.lat, this.lon);
  final double lat, lon;

  /// Meters to [other]. Flat-earth maths is well within a meter at city range.
  double to(Spot other) {
    final dLat = (other.lat - lat) * 111320;
    final dLon = (other.lon - lon) * 111320 * math.cos((lat + other.lat) / 2 * math.pi / 180);
    return math.sqrt(dLat * dLat + dLon * dLon);
  }
}

class Station {
  const Station({required this.index, required this.id, required this.brand, required this.place, required this.spot});

  /// Position in [StationBook.all]; the map uses it as the feature id.
  final int index;
  final String id, brand, place;
  final Spot spot;

  /// "Shell, West Avenue", or just the brand when the street is unknown.
  String get title => place.isEmpty ? brand : '$brand, $place';
}

/// Every gas station in the Philippines, bundled with the app so the map works
/// before anyone has reported anything, and without a signal.
class StationBook {
  StationBook(this.all) : _byId = {for (final s in all) s.id: s};

  final List<Station> all;
  final Map<String, Station> _byId;

  Station? operator [](String id) => _byId[id];

  static Future<StationBook> load() async => parse(await rootBundle.loadString('assets/data/stations.tsv'));

  static StationBook parse(String tsv) {
    final list = <Station>[];
    for (final line in tsv.split('\n')) {
      final c = line.split('\t');
      if (c.length < 5) continue;
      list.add(Station(index: list.length, id: c[0], brand: c[1], place: c[2], spot: Spot(double.parse(c[3]), double.parse(c[4]))));
    }
    return StationBook(list);
  }

  /// Stations within [meters] of [from], nearest first.
  List<Station> near(Spot from, double meters) {
    final dLat = meters / 111320, dLon = dLat / math.cos(from.lat * math.pi / 180);
    final hits = <(double, Station)>[];
    for (final s in all) {
      if ((s.spot.lat - from.lat).abs() > dLat || (s.spot.lon - from.lon).abs() > dLon) continue;
      final m = from.to(s.spot);
      if (m <= meters) hits.add((m, s));
    }
    hits.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final h in hits) h.$2];
  }
}
