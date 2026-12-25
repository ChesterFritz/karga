"""Turns the OpenStreetMap export into the app's station list (and the server's).

Refresh the export with this Overpass query, saved as tool/osm/stations.json:
  [out:json][timeout:120];area["ISO3166-1"="PH"][admin_level=2]->.a;
  nwr["amenity"="fuel"](area.a);out center tags;
tool/fetch_places.py refreshes tool/osm/places.json.
Data (c) OpenStreetMap contributors, ODbL.
"""
import collections, csv, json, math, pathlib, re

ROOT = pathlib.Path(__file__).resolve().parent.parent
BRANDS = {
    'seaoil': 'SEAOIL', 'unioil': 'Unioil', 'uni oil': 'Unioil', 'cleanfuel': 'Cleanfuel', 'clean fuel': 'Cleanfuel',
    'total': 'Total', 'totalenergies': 'Total', 'total energies': 'Total', 'flying v': 'Flying V', 'flyingv': 'Flying V',
    'petron': 'Petron', 'shell': 'Shell', 'caltex': 'Caltex', 'phoenix': 'Phoenix', 'phoenix petroleum': 'Phoenix',
    'ptt': 'PTT', 'jetti': 'Jetti', 'petro gazz': 'Petro Gazz', 'petrogazz': 'Petro Gazz', 'uno': 'Uno Fuel', 'uno fuel': 'Uno Fuel',
    'rephil': 'RePhil', 'ecooil': 'EcoOil', 'eco oil': 'EcoOil', 'jade blue': 'Jade Blue', 'jadeblue': 'Jade Blue',
    'power fill': 'Powerfill', 'powerfill': 'Powerfill', 'metro': 'Metro Oil', 'metro oil': 'Metro Oil', 'landers-caltex': 'Caltex',
}

def clean(s): return re.sub(r'\s+', ' ', (s or '').replace('\t', ' ')).strip()

def brand(t):
    raw = clean(t.get('brand') or t.get('name') or t.get('operator'))
    if not raw: return 'Gas station'
    key = re.sub(r'\s+(gas(oline)?|fuel|service|filling|petrol)?\s*station$', '', raw.lower()).strip()
    if key in BRANDS: return BRANDS[key]
    first = key.split(' - ')[0].split(',')[0].strip()
    if first in BRANDS: return BRANDS[first]
    return raw[:28].strip()

def place(t):
    street = clean(t.get('addr:street'))
    area = clean(t.get('addr:city') or t.get('addr:town') or t.get('addr:municipality') or t.get('addr:suburb') or t.get('addr:village'))
    return street or area

rows, grid = [], collections.defaultdict(list)
for e in json.load(open(ROOT / 'tool/osm/stations.json'))['elements']:
    c = e if 'lat' in e else e.get('center')
    t = e.get('tags', {})
    if not c or t.get('disused') == 'yes' or t.get('access') in ('private', 'no'): continue
    r = dict(id=e['type'][0] + str(e['id']), brand=brand(t), place=place(t), lat=round(c['lat'], 6), lon=round(c['lon'], 6))
    cell = (int(r['lat'] * 500), int(r['lon'] * 500))
    twin = next((o for dx in (-1, 0, 1) for dy in (-1, 0, 1) for o in grid[(cell[0] + dx, cell[1] + dy)]
                 if (o['brand'] == r['brand'] or 'Gas station' in (o['brand'], r['brand']))
                 and math.hypot((o['lat'] - r['lat']) * 111320, (o['lon'] - r['lon']) * 107500) < 40), None)
    if twin:                                   # the same station mapped twice
        if twin['brand'] == 'Gas station': twin['brand'] = r['brand']
        twin['place'] = twin['place'] or r['place']
        continue
    rows.append(r); grid[cell].append(r)

# About half the stations have no street. Name the closest neighborhood instead.
near = collections.defaultdict(list)
for lat, lon, name, kind in json.load(open(ROOT / 'tool/osm/places.json')):
    near[(int(lat * 20), int(lon * 20))].append((lat, lon, clean(re.sub(r'\s*\(.*?\)', '', name))))
for r in rows:
    if r['place']: continue
    c = (int(r['lat'] * 20), int(r['lon'] * 20))
    hits = [(math.hypot((la - r['lat']) * 111320, (lo - r['lon']) * 107500), n)
            for dx in (-1, 0, 1) for dy in (-1, 0, 1) for la, lo, n in near[(c[0] + dx, c[1] + dy)]]
    if hits and min(hits)[0] < 4000: r['place'] = 'near ' + min(hits)[1]

rows.sort(key=lambda r: r['id'])
(ROOT / 'assets/data/stations.tsv').write_text(''.join(f"{r['id']}\t{r['brand']}\t{r['place']}\t{r['lat']}\t{r['lon']}\n" for r in rows))
with open(ROOT / 'server/stations.csv', 'w', newline='') as f:
    w = csv.writer(f); w.writerow(['id', 'brand', 'place', 'lat', 'lon'])
    w.writerows([r['id'], r['brand'], r['place'], r['lat'], r['lon']] for r in rows)
print(len(rows), 'stations;', sum(not r['place'] for r in rows), 'without a street or town;', sum(r['brand'] == 'Gas station' for r in rows), 'unnamed')
print(collections.Counter(r['brand'] for r in rows).most_common(12))
