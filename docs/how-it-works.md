# How it works

For developers. This is why Karga behaves and looks the way it does, and where to find it in the code.
To use the app, read the [manual](manual.md). To build it, read the [build guide](build.md).

- [The parts](#the-parts)
- [Price rules](#price-rules)
- [Loading prices](#loading-prices)
- [Design rules](#design-rules)
- [Movement](#movement)
- [Light and dark](#light-and-dark)
- [The map](#the-map)
- [Location and battery](#location-and-battery)
- [Alerts](#alerts)
- [Privacy by design](#privacy-by-design)

## The parts

```mermaid
flowchart LR
    subgraph phone ["Phone"]
        S["Screens<br>lib/screens"] --> A["AppState<br>lib/app_state.dart"]
        A --> P{PriceSource}
        P --> M["SamplePrices<br>made up, on the phone"]
        P --> V[ServerPrices]
        R["Alert service<br>lib/ride"] --> P
    end
    V --> D[("Supabase<br>server/schema.sql")]
    S --> T["OpenFreeMap<br>map tiles"]
```

- **`AppState`** holds what the screens share: the position, the prices loaded so far and the chosen fuel. Screens get it through `AppScope` and redraw when it changes.
- **`PriceSource`** is where prices come from. `PriceSource.create` picks `ServerPrices` if the app was built with `KARGA_URL`, and `SamplePrices` if not. The rest of the app only asks `isSample`, to say that prices are not real.
- **`StationBook`** is the list of all stations, bundled with the app. The map and the search for the nearest station work before anyone has reported anything, and without a signal.
- **`Settings`** is everything the app remembers about a driver, in the phone's own storage.

There is no state management package and no code generation.

## Price rules

A price belongs to one station and one fuel. The rules are in `applyReport` in `lib/data/prices.dart`:

| What a driver reports | What happens |
|---|---|
| The first price of the week | It shows at once, with one driver |
| The price that is shown | One more driver agrees. The same phone is not counted twice |
| A different price | It waits beside the shown one. The shown price stays |
| The price that is waiting, from a second driver | It becomes the price, with two drivers. The old one goes to the history |
| A different price, where only this driver reported the shown one | It is a correction and replaces their own price at once |

**A new week starts on Tuesday at 6 AM, Manila time.** Pump prices in the Philippines usually change on Tuesday mornings. A price whose latest report is older than that is outdated (`isOld`). It goes behind all current prices, and a single new report replaces it.

**One phone counts once** per price, station and week. On the server it must be within 2 km of the station, and may send 30 reports an hour.

**Cheapest** is decided in `cheapestOf`. Outdated prices never win. Neither does a lone report ₱5 or more below the middle price nearby. That is more likely a typo or a prank than a bargain, and it should not send anyone across town.

**The rules live twice,** in `lib/data/prices.dart` and in `server/schema.sql`, with matching tests in `test/rules_test.dart` and `server/test.sql`. Keep them in step. The app's copy runs the sample version. With a server, only the server's copy counts.

There is one small difference. The server looks at every report since the shown price began, so two drivers with the same price agree even if someone reported a third price in between. The app's copy remembers one waiting price only.

## Loading prices

- **Only the chosen fuel is loaded,** to spare people's mobile data. A price board loads all fuels of its one station.
- **An area is 12 km around a spot.** It is loaded again after 3 minutes, or when the driver or the map has moved more than 4 km. The list first looks within 3 km, then 6, then 12, until it has six stations.
- **Large areas come in pages.** Supabase gives at most 1,000 rows per answer, and Metro Manila has more stations than that. `ServerPrices.near` goes on after the last row it received, until a page is not full. This is why the project's "Max rows" setting must stay at 1000. A lower one would look like the end, and the cheapest station could be among those left out.
- **"Cheapest within 3 km" is only said where every nearby price was loaded** (`AppState.covers`).
- **A missing price has a reason:** not reported, still loading, or no signal (`Missing`). The app does not say "No reports yet" before it knows.
- **A slow answer cannot undo a report.** Prices that this driver reported since the question was asked are kept (`_merge`).
- **Without a signal,** the prices already loaded stay, with a note.

## Design rules

- **Bold means agreement.** A number runs from thin for one driver to heaviest from twenty (`weightFor`). So words stay in two quiet weights, or a bold price would not stand out.
- **Hollow means outdated.** A price from before the last Tuesday loses its fill, and its sign on the map gets a dashed edge.
- **Yellow means cheapest** and nothing else. It is always said in words too, so nobody has to see the color.
- **Words use five sizes and two weights:** `Txt` in `lib/ui/tint.dart`. Spacing goes in steps of 4, and page edges are 16.
- **Buttons are large.** People use this at a pump, sometimes with gloves. The main ones are 60 points high, and nothing to tap is under 48.
- **Large text must fit.** The app follows the phone's text size up to 1.6 times. A test opens the main screens on a 360 by 640 phone at that size.
- **The station and alert pages stay petrol** in light and dark, like a roadside board.

## Movement

Things move only to show what changed. Prices roll like the counter on a pump, gas pours into the tank and sloshes, a page grows out of what was tapped, and rows slide to their new place in the list. Nothing loops for decoration.

| File | What it moves |
|---|---|
| `lib/ui/motion.dart` | The common rhythm, pages that grow, light passing over a price |
| `lib/ui/meter.dart` | Rolling numbers |
| `lib/ui/liquid.dart` | Gas in the tank, and the wave when the app opens |
| `lib/ui/glide.dart` | Rows changing places |
| `lib/ui/road.dart` | The road on the alert page. It moves by the meters really traveled |
| `lib/ui/dusk.dart` | The change between light and dark |

All of it is instant when the phone asks for less motion or battery is being saved. Every animation takes its time from `Move.of`, or asks `Move.still` first. Do the same in new code.

The gas in the tank stays level when the phone tilts. The tilt is never stored or sent.

## Light and dark

`Tint.day` and `Tint.night` hold all colors. `Tint.of(context)` picks one by the brightness that `MediaQuery` reports.

A look chosen in Settings (`Settings.look`: same as phone, light or dark) works in that same place. `ByLook` in `lib/ui/dusk.dart` sits above the whole app and replaces the phone's brightness in `MediaQuery`. The Flutter theme and `Tint.of` both read it from there, so they cannot disagree. A chosen look also holds when Android turns its own dark theme on, for example with the battery saver.

`Dusk`, in the same file, makes the change visible. It takes a picture of the old screen, switches the colors underneath, and lets the new ones spread from the spot that was tapped. The map gets a new style and draws its signs again.

## The map

The map is MapLibre with a style made in the app's own colors (`lib/ui/map_style.dart`). The tiles come from OpenFreeMap.

- **It always fills the screen behind the list,** so opening it to full size moves nothing.
- **The app itself aims the map at the open part** (`_south` in `lib/screens/home_screen.dart`). MapLibre can be told which edges are covered, but on Android it forgets that with every move.
- **Keep it cheap to draw.** It once dropped to 20 frames a second while dragging: every sign had a rank of its own, and the map draws each rank and each tile separately. So signs share four ranks, stations are cut into large tiles, and the tilt stays at 36 degrees.
- **The cheapest sign goes first,** so it is never the one hidden when signs overlap.
- **Signs are pictures** that the app paints itself (`lib/ui/sign_painter.dart`), because the map's own text cannot do the bold, hollow and yellow rules.

## Location and battery

**Only the app asks the phone for the position.** It tells the map where to put the blue dot (`ManualLocationSource`), because the map by itself would ask every second. The app stops asking when it leaves the screen.

**Low battery mode** is on when the phone saves battery, or when the driver chose "Always save battery" (`lib/data/saver.dart`, `Settings.saveBattery`). Android's Battery Saver and Low Power Mode on iPhone both count. On Android, `MainActivity.kt` tells the open app the moment it is switched.

| | Normal | Saving battery |
|---|---|---|
| Animations | On | Off |
| Map | Tilted | Flat |
| Tilt sensor | On in the tank page | Off |
| Position, app open | Every 2 seconds | Every 15 seconds |
| Position, alerts on | Every 6 seconds | Every 20 seconds, but every 6 near the station |
| Prices, alerts on | At most every 8 minutes, or after 3 km | At most every 15 minutes, or after 3 km |

The alerts go back to full pace near the station, so they are not late.

One trap: `geolocator` hands out one shared stream of positions. Until the old stream has really ended, a new one gets the old pace. `RideEngine._listen` waits for that end, and a test in `test/screens_test.dart` checks it.

## Alerts

The alerts are a side feature. They sound near the cheapest station during a trip, also with another app open or the screen off.

On Android they run in a foreground service with its own notification and a Stop button. A foreground service here means **a second Dart isolate**: it shares no memory with the app.

- `RideControl` (`lib/ride/ride_control.dart`) lives in the app. It starts and stops the service and passes messages.
- `RideEngine` (`lib/ride/ride_engine.dart`) lives in the service. It has its own copies of the station list, the settings, the prices and `saver`, and reads the battery setting by itself, as it can run without the app.
- When something changes in the app, it sends `reload` and the service reads the settings again. That is why `Settings.load` asks the storage for fresh values.
- Only the app reports prices, never the service. The two cannot spoil each other's sign-in.

`RideWatcher` (`lib/ride/ride_watcher.dart`) decides when to sound, without any phone parts, so it is easy to test. It stays quiet unless all of this is true:

- The cheapest station is within the chosen distance: 300 m, 500 m or 1 km.
- The driver is moving toward it.
- There are at least two current prices nearby, so "cheapest" means something.
- The last alert was at least 20 minutes ago.
- This station was not announced in the last 4 hours, unless its price has dropped since.

On iPhone the engine would run inside the app. That has never been tried. See [the known gaps](build.md#iphone).

## Privacy by design

- **Vehicle and tank details never leave the phone.** Android's Google backup is off, and so is the copy to a new phone (`AndroidManifest.xml`, `res/xml/keep_on_phone.xml`).
- **Reading prices needs no sign-in.** The app asks for whole map squares of about 5 km, so the server does not learn where exactly someone is.
- **A report sends the position once.** `report_price` in `server/schema.sql` checks that it is within 2 km and does not store it. What is stored: the station, the fuel, the price, the time and a random user number.
- **The first report creates an anonymous sign-in.** It has no name, email address or phone number. It lets the server count each phone once.
- **Who reported what cannot be read** through the app's key. Row level security closes that table, and nobody can write to any table directly. Reports go through one function that checks them.
- **Two phones reporting at the same moment** cannot trick the count or the hourly limit. The function takes one report per phone, and per station and fuel, at a time.
- **OpenFreeMap sends the map tiles.** Like any website, it sees the phone's internet address and which part of the map is asked for. The app adds nothing to that.

The version for users is the [privacy policy](../assets/text/privacy.md).
