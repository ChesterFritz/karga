import 'dart:convert';
import 'dart:ui';

import 'tint.dart';

/// A quiet street map in the app's colours, so the price signs stand out.
/// Tiles: OpenFreeMap, OpenMapTiles schema, OpenStreetMap data.
String mapStyle(Tint ink) {
  String c(Color v) => '#${(v.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  List<Object> grow(List<num> stops) => ['interpolate', ['exponential', 1.5], ['zoom'], ...stops];
  Map<String, Object> road(String id, List<String> classes, Color color, List<num> width, {int from = 5}) => {
    'id': id, 'type': 'line', 'source': 'map', 'source-layer': 'transportation', 'minzoom': from,
    'filter': ['all', ['==', ['geometry-type'], 'LineString'], ['in', ['get', 'class'], ['literal', classes]]],
    'layout': {'line-cap': 'round', 'line-join': 'round'},
    'paint': {'line-color': c(color), 'line-width': grow(width)},
  };
  Map<String, Object> names(String id, List<String> classes, double size, int from) => {
    'id': id, 'type': 'symbol', 'source': 'map', 'source-layer': 'transportation_name', 'minzoom': from,
    'filter': ['in', ['get', 'class'], ['literal', classes]],
    'layout': {
      'symbol-placement': 'line', 'text-field': ['coalesce', ['get', 'name:latin'], ['get', 'name']],
      'text-font': ['Noto Sans Bold'], 'text-size': size, 'symbol-spacing': 320,
    },
    'paint': {'text-color': c(ink.soft), 'text-halo-color': c(ink.dark ? ink.land : ink.road), 'text-halo-width': 1.6},
  };
  const big = ['motorway', 'trunk', 'primary'], mid = ['secondary', 'tertiary'], small = ['minor', 'service'];
  return jsonEncode({
    'version': 8,
    'glyphs': 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
    'sources': {'map': {'type': 'vector', 'url': 'https://tiles.openfreemap.org/planet'}},
    'layers': [
      {'id': 'land', 'type': 'background', 'paint': {'background-color': c(ink.land)}},
      {'id': 'park', 'type': 'fill', 'source': 'map', 'source-layer': 'park', 'paint': {'fill-color': c(ink.park)}},
      {
        'id': 'green', 'type': 'fill', 'source': 'map', 'source-layer': 'landcover',
        'filter': ['in', ['get', 'class'], ['literal', ['wood', 'grass']]],
        'paint': {'fill-color': c(ink.park), 'fill-opacity': .6},
      },
      {'id': 'water', 'type': 'fill', 'source': 'map', 'source-layer': 'water', 'paint': {'fill-color': c(ink.water)}},
      {
        'id': 'river', 'type': 'line', 'source': 'map', 'source-layer': 'waterway',
        'paint': {'line-color': c(ink.water), 'line-width': grow([10, .5, 16, 4])},
      },
      road('small', small, ink.road, [12, .4, 15, 2.2, 18, 11], from: 12),
      road('mid-edge', mid, ink.roadEdge, [9, .6, 14, 5, 18, 23], from: 9),
      road('big-edge', big, ink.roadEdge, [6, 1, 14, 9, 18, 30]),
      road('mid', mid, ink.road, [9, .3, 14, 3.6, 18, 20], from: 9),
      road('big', big, ink.road, [6, .6, 14, 7, 18, 27]),
      names('mid-names', mid, 12, 14),
      names('big-names', big, 13, 12),
      {
        'id': 'places', 'type': 'symbol', 'source': 'map', 'source-layer': 'place', 'maxzoom': 14,
        'filter': ['in', ['get', 'class'], ['literal', ['city', 'town', 'suburb', 'village']]],
        'layout': {
          'text-field': ['coalesce', ['get', 'name:latin'], ['get', 'name']], 'text-font': ['Noto Sans Bold'],
          'text-size': ['match', ['get', 'class'], 'city', 17, 'town', 14, 12], 'symbol-sort-key': ['get', 'rank'],
        },
        'paint': {'text-color': c(ink.soft), 'text-halo-color': c(ink.land), 'text-halo-width': 1.6},
      },
    ],
  });
}
