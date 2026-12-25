"""Downloads Philippine place names from OpenStreetMap in small tiles."""
import json, pathlib, sys, time, urllib.parse, urllib.request
OUT = pathlib.Path(__file__).resolve().parent / 'osm/places.json'
HOSTS = ['https://overpass-api.de/api/interpreter', 'https://overpass.private.coffee/api/interpreter']
TILES = [(4.5, 116.5, 8, 127), (8, 116.5, 10, 127), (10, 116.5, 11.5, 127), (11.5, 116.5, 13.5, 127), (13.5, 119, 14.4, 125), (14.4, 119, 15.2, 125), (15.2, 119, 16.6, 123), (16.6, 119, 21.5, 123)]
done = {}
for t in TILES:
    q = f'[out:json][timeout:40];node["place"~"^(city|town|suburb|quarter|village|neighbourhood)$"]["name"]({",".join(map(str, t))});out body qt;'
    for go in range(6):
        try:
            r = urllib.request.Request(HOSTS[go % 2], urllib.parse.urlencode({'data': q}).encode(), {'User-Agent': 'osm-place-names/1.0'})
            for e in json.load(urllib.request.urlopen(r, timeout=50))['elements']: done[e['id']] = [e['lat'], e['lon'], e['tags']['name'], e['tags']['place']]
            print(t, len(done), flush=True); break
        except Exception as x: print(t, x, flush=True); time.sleep(4 + 4 * go)
    else: sys.exit('gave up')
OUT.write_text(json.dumps(list(done.values()), ensure_ascii=False)); print('saved', len(done))
