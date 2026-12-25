<p align="center"><img src="docs/images/hero.png" alt="Karga: a map of gas stations with their prices, and the cheapest one in yellow" width="100%"></p>

<p align="center">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-FFCF24?style=for-the-badge&labelColor=00414C"></a>
  <img alt="For Android" src="https://img.shields.io/badge/for-Android-FFFFFF?style=for-the-badge&labelColor=00414C">
  <img alt="Built with Flutter 3.47" src="https://img.shields.io/badge/Flutter-3.47-C8DFE1?style=for-the-badge&labelColor=00414C">
  <img alt="Status: beta test" src="https://img.shields.io/badge/status-beta_test-FFB27A?style=for-the-badge&labelColor=00414C">
</p>

<p align="center">
  <a href="#download"><b>Download</b></a> ·
  <a href="#what-it-does"><b>What it does</b></a> ·
  <a href="#about-this-project"><b>About this project</b></a> ·
  <a href="#how-it-works"><b>How it works</b></a> ·
  <a href="#build-your-own"><b>Build your own</b></a> ·
  <a href="#documentation"><b>Documentation</b></a>
</p>

**Karga shows what gas costs near you in the Philippines, as reported by the people who fill up there.**
Each price says how many drivers reported it and when, so you can tell a solid price from a lone or old one.

A project by [Chester Fritz Morcoso](https://github.com/ChesterFritz).

> [!IMPORTANT]
> **This is a small project of mine, built with AI. For now it is a beta test,** so expect rough edges.
>
> **It just went live,** so the map starts without prices. They appear as people log them. The pictures below show sample prices.
> It has run on an Android emulator only, never on a real phone or an iPhone.

## Download

**[Get the latest version for Android](https://github.com/ChesterFritz/karga/releases/latest).** The page says what is new, what to expect and how to install it.
You need Android 7.0 or newer. The iPhone version comes later.

## What it does

<p>
  <img src="docs/images/map.png" alt="The main screen: a map with price signs above a list of stations, cheapest first" width="24%">
  <img src="docs/images/station.png" alt="A station drawn as a price board, with five fuels and the number of drivers behind each price" width="24%">
  <img src="docs/images/log.png" alt="Logging a price: four large digits above a number pad" width="24%">
  <img src="docs/images/tank.png" alt="My tank: a gauge to drag, and what filling it up costs" width="24%">
</p>

- **Map and list.** Nearby prices for your fuel, cheapest first. The map can fill the whole screen.
- **How sure a price is.** The more drivers agree, the bolder the number. A hollow number is from before this week's price change.
- **Your tank.** Drag the gauge to what you have left. Every station then shows what a full tank costs, or how far ₱100 goes.
- **Log a price.** Type what the pump says, or one tap on "Same price" when the board still matches.
- **Light, dark or like your phone.** Pick a look in Settings.
- **Low battery mode.** It follows your phone's battery saver, or stays on if you want. Nothing moves and your location is read less often.
- **Alerts, if you want them.** Your phone can sound when you get close to the cheapest station on a trip.

<p>
  <img src="docs/images/tour.gif" alt="A short tour of the app in motion" width="24%">
  <img src="docs/images/map-full.png" alt="The map filling the whole screen" width="24%">
  <img src="docs/images/map-dark.png" alt="The main screen in the dark look" width="24%">
  <img src="docs/images/settings.png" alt="The settings page" width="24%">
</p>

New to the app? The [manual](docs/manual.md) goes through every screen.

## About this project

I wanted an app where people share what gas costs near them, and where you can see the date and how many drivers stand behind each price.
It is made for people who drive for a living: motorcycle taxi and delivery riders, taxi and ride-hailing drivers.

**My part.** The idea, who it is for, and what goes into it: the number of drivers and the date on every price, the cost of filling your own tank or buying ₱500 of gas,
the full-screen map, the low battery mode and the settings. I chose the database, looked at versions of the app in an emulator and said what to change.

**The AI's part.** [Claude Code](https://claude.com/claude-code) designed the screens and wrote the code, the tests and these documents, following my directions.

**Worth a look**

- **Security.** The database checks every report itself, so a changed app cannot go around the rules. App users cannot see who reported what. See [`server/schema.sql`](server/schema.sql).
- **Privacy.** No account and no tracking. Your position is checked once when you report a price, and is not saved with it. See [your data](#your-data).
- **Tests.** The app and the database rules each have their own automatic tests, in [`test`](test) and [`server/test.sql`](server/test.sql).
- **Open data.** All 10,729 gas stations come from OpenStreetMap.

**Where it stands.** The app and its server went live on December 26, 2026, as a beta. So far it has only been tested on an Android emulator. Next come tests on real phones, the Play Store and the iPhone version.

## How it works

Nobody sets the prices. Drivers do, and the app only shows what they agree on.

1. **The first report shows at once,** in a thin number. One driver is better than nothing.
2. **Every driver who sees the same price adds weight.** Twenty drivers make the number as bold as it gets.
3. **A different price waits.** It shows beside the current one until a second driver saw it too. Then it takes over, so one typo or prank cannot change a price.
4. **You can fix your own mistake** as long as nobody else has agreed with it.
5. **Tuesday 6 AM starts a new week.** That is when pump prices usually change in the Philippines. Older prices turn hollow and move to the end of the list, and one new report replaces them.

```mermaid
flowchart TD
    A["You report a pump price"] --> B{"Within 2 km<br>of the station?"}
    B -- No --> X["Not accepted"]
    B -- Yes --> C{"Is there a price<br>from this week?"}
    C -- No --> D["Your price shows at once"]
    C -- "Yes, the same" --> E["One more driver agrees<br>The number gets bolder"]
    C -- "Yes, a different one" --> F{"Did only you<br>report that one?"}
    F -- Yes --> G["Your price corrects it"]
    F -- No --> H["Your price waits beside it"]
    H --> I{"Has a second driver<br>seen your price?"}
    I -- Yes --> J["It becomes the price here"]
    I -- Not yet --> H
```

Yellow means one thing in Karga: the cheapest. A lone report far below everyone else never gets it.
The 2 km check happens on the server, so the sample version you build yourself does not have it.

More detail, and how the app is put together: [How it works](docs/how-it-works.md).

## Run it from the code

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.47 and an Android emulator, or an Android phone with USB debugging.

```sh
git clone https://github.com/ChesterFritz/karga.git
cd karga
flutter pub get
flutter run
```

This starts Karga with sample prices, kept on your device. It needs no server and no keys. The map itself needs an internet connection.

> [!TIP]
> An emulator usually thinks it is in California, where Karga knows no stations. Send it to Quezon City with
> `adb emu geo fix 121.02 14.65` (longitude first).

## Build your own

```sh
flutter build apk --release
```

The app ends up in `build/app/outputs/flutter-apk/app-release.apk`.

The [build guide](docs/build.md) starts from an empty computer and goes all the way: the tools, the tests, a local server,
your own shared server on Supabase, signing for Google Play, the iPhone version, and making Karga for another country.

## How it is built

| Part | Used for | Why |
|---|---|---|
| [Flutter](https://flutter.dev) and Dart | The whole app | One project for Android and iPhone, and full control over drawing |
| [MapLibre](https://maplibre.org) | The map | Open source, styled in the app's own colors, no key |
| [OpenFreeMap](https://openfreemap.org) | Map tiles | Free, no account, keeps no internet addresses in its access logs |
| [OpenStreetMap](https://www.openstreetmap.org) | 10,729 gas stations | Open data, bundled with the app so the list also works without a signal |
| [Supabase](https://supabase.com) (PostgreSQL) | Shared prices | The rules run inside the database, so no phone can go around them |

```
lib/data      prices, stations, settings, and where prices come from
lib/screens   one file per page
lib/ui        colors, words, movement, the map style
lib/ride      the alerts, which run on their own on Android
assets        station list, fonts, and the texts shown in the app
server        database rules, their tests, and a local test server
test          rules, screens and the server client
tool          builds the station list and the icons
docs          the guides
```

## Your data

- There is no account, no ads and no tracking. Your vehicle and tank details stay on your phone.
- When you report a price, the app sends your position once, to check that you are at the station. The server does not store it.
- Your first report gives your phone a random sign-in, so each phone counts once.

The full text is in the [privacy policy](assets/text/privacy.md).

## Documentation

- [Manual](docs/manual.md): how to use every part of the app
- [Build guide](docs/build.md): build it, run a server, publish it, or adapt it
- [How it works](docs/how-it-works.md): the rules and the code, for developers
- [Terms of service](assets/text/terms.md) and [privacy policy](assets/text/privacy.md): the same texts the app shows

## Contributing

Bug reports, ideas and pull requests are welcome in the [issues](https://github.com/ChesterFritz/karga/issues). Before you open a pull request:

- Run `flutter analyze` and `flutter test`. Both should come out clean.
- The price rules live twice, in `lib/data/prices.dart` and `server/schema.sql`. Change both, and their tests in `test/rules_test.dart` and `server/test.sql`.
- A wrong or missing gas station is best fixed on [OpenStreetMap](https://www.openstreetmap.org), where everyone gains from it. The app picks it up when the station list is rebuilt.

## Known limits

- The app is new, so most places have no prices yet.
- The server runs on a free plan. It can be slow or away for a while.
- Not yet tried on a real phone. How much the low battery mode saves has not been measured.
- The iPhone version has never been built. [Some parts need work first](docs/build.md#iphone).
- Philippines only, and English only.
- Some phones close apps to save battery, which also stops the alerts.

## License and credits

The code is under the [MIT license](LICENSE), so you may use, change and share it. Some parts have their own terms, listed in [NOTICE.md](NOTICE.md):

- **Station list:** © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), under the Open Database License (ODbL). A changed list has to stay under it.
- **Map:** [OpenFreeMap](https://openfreemap.org), © [OpenMapTiles](https://openmaptiles.org), data from OpenStreetMap.
- **Font:** Sofia Sans, under the [SIL Open Font License](assets/fonts/OFL.txt).

Karga is not connected to any gas company. Station names are used only to say which station is meant, and belong to their owners.
