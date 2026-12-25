# Build guide

How to build Karga yourself, from an empty computer to your own version with a shared server.

- [What you need](#what-you-need)
- [Get the code and run it](#get-the-code-and-run-it)
- [Build the app file](#build-the-app-file)
- [Run the tests](#run-the-tests)
- [Try it with a server on your computer](#try-it-with-a-server-on-your-computer)
- [Go live with Supabase](#go-live-with-supabase)
- [Sign it for Google Play](#sign-it-for-google-play)
- [iPhone](#iphone)
- [Refresh the station list](#refresh-the-station-list)
- [Make it your own](#make-it-your-own)
- [Another country](#another-country)
- [Before a public launch](#before-a-public-launch)

The first three sections are enough to get the test version on a phone. It uses made-up prices and needs no server and no keys.

## What you need

| Tool | Version | Needed for |
|---|---|---|
| [Flutter](https://docs.flutter.dev/get-started/install) | 3.47.9 (it brings Dart 3.13.7) | Everything |
| [Android Studio](https://developer.android.com/studio) | A recent one | The Android SDK, an emulator, and Java |
| Java (JDK) | 17 or newer | Android builds. The one inside Android Studio works |
| Android SDK Platform | 37 to build, 36 is the target | Android builds |
| [Node.js](https://nodejs.org) | 18 or newer | Only the local server |
| [Podman](https://podman.io) | Any recent one | Only the local server and the database tests |
| Python | 3 | Only to rebuild the station list |
| A Mac with Xcode | A recent one | Only the iPhone version |

A newer Flutter may work too, but this is the version Karga is built and tested with. The app runs on Android 7.0 (API 24) and newer.

You can work on Linux, macOS or Windows. The scripts in `server/` are for Linux and macOS. On Windows, run them in WSL.

**Set it up:**

1. Install Android Studio and open it once, so it installs the Android SDK. In **SDK Manager**, tick **Android SDK Platform 37** and,
   under SDK Tools, **Android SDK Command-line Tools**.
2. In **Device Manager**, create a phone with a system image that has **Google Play** or **Google APIs**, or connect your own phone
   with USB debugging turned on.
3. Install Flutter, then accept the Android licenses and check everything:

```sh
flutter doctor --android-licenses
flutter doctor
```

Flutter and the Android toolchain should have a green check. You can ignore the lines about Chrome, Linux, Windows and Xcode.

If the build later complains about Java, point Flutter at a JDK, for example the `jbr` folder inside Android Studio:

```sh
flutter config --jdk-dir=/path/to/android-studio/jbr
```

## Get the code and run it

```sh
git clone https://github.com/ChesterFritz/karga.git
cd karga
flutter pub get
flutter devices     # your emulator or phone should be in this list
flutter run
```

The first build takes several minutes, because Gradle downloads what it needs. Later ones are much faster.
While `flutter run` is active, press `r` to load your changes, `R` to start over and `q` to stop.

Some things to know about the test version:

- **An emulator usually thinks it is in California,** where Karga knows no stations. Send it to Quezon City. Longitude comes first.
  `adb` is in the `platform-tools` folder of the Android SDK:

  ```sh
  adb emu geo fix 121.02 14.65
  ```

- **Prices are made up** by `SamplePrices` in `lib/data/price_source.dart`. They stay the same for a station all week.
- **Prices you log stay on the phone.** The check that you are within 2 km of a station happens on the server, so it is missing here.
- **The map needs an internet connection.** The station list does not.

## Build the app file

```sh
flutter build apk --release
```

The file is `build/app/outputs/flutter-apk/app-release.apk`, about 80 MB. It runs on every kind of Android phone.

For smaller files, build one for each kind of processor:

```sh
flutter build apk --release --split-per-abi
```

That gives three files in the same folder. `app-arm64-v8a-release.apk` is the one for almost every current phone.
`app-armeabi-v7a-release.apk` is for old phones and `app-x86_64-release.apk` for emulators.

**Install it** on a connected phone or a running emulator:

```sh
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

You can also copy the file to a phone and open it there. Android asks for permission to install apps from that place.

The release build is signed with a debug key for now. That is fine for trying it out, but not for Google Play. See [Sign it for Google Play](#sign-it-for-google-play).

## Run the tests

```sh
flutter analyze     # should say: No issues found
flutter test        # price rules, screens and the server client
server/test.sh      # the same price rules in the database, needs Podman
```

`server/test.sh` starts a throwaway PostgreSQL container, runs `server/schema.sql` twice to show that this is safe, and then checks every rule.
Each passing check prints a line that starts with `ok`.

The price rules live twice: in `lib/data/prices.dart` for the app and in `server/schema.sql` for the server. If you change one, change the other,
and both tests: `test/rules_test.dart` and `server/test.sql`.

## Try it with a server on your computer

This runs the real database rules with the real station list, without an account anywhere. You need Podman and Node.js.

1. Start it, and leave it running. Ctrl+C stops it and throws its data away:

   ```sh
   server/dev.sh
   ```

2. In another terminal, let some pretend phones report prices:

   ```sh
   node server/phones_test.mjs
   ```

   It ends with `phones test passed`.

3. Start the app against it, on an emulator:

   ```sh
   flutter run --dart-define=KARGA_URL=http://10.0.2.2:54321 --dart-define=KARGA_KEY=$(node server/dev.mjs key)
   ```

`10.0.2.2` is how an Android emulator reaches your computer. On a phone connected by USB, run `adb reverse tcp:54321 tcp:54321` first and use
`http://127.0.0.1:54321` instead.

At the start there are no prices, apart from those of the pretend phones. Move the emulator next to a station and log one. From further than 2 km away, the server refuses it.

The two values are read when the app is built. Without `KARGA_URL`, the app uses sample prices. With it, everything that says "sample" goes away.

## Go live with Supabase

[Supabase](https://supabase.com) hosts the PostgreSQL database that all phones share. Karga needs no other server.

You need a free account and the [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started). Tested with CLI 3.8.0.
Run everything from the project's folder.

1. **Sign in** and create a project. For the Philippines, `ap-southeast-1` (Singapore) is the closest region.
   Choose a long database password and keep it somewhere safe. The app never needs it.

   ```sh
   supabase login
   supabase orgs create Karga
   supabase projects create karga --org-id ORG --region ap-southeast-1 --db-password PASSWORD
   ```

   The last command shows the project's address, `https://PROJECT.supabase.co`. Use that `PROJECT` name below.

2. **Create the tables and rules.** Running this again later is safe.

   ```sh
   supabase db query --remote=PROJECT -f server/schema.sql
   ```

3. **Add the stations.** On the website, open the table `stations` in the table editor and import `server/stations.csv`. It has 10,729 rows.
4. **Apply the settings** in `server/supabase/config.jsonc`. The first command only shows what would change.

   ```sh
   supabase config diff --remote=PROJECT --workdir server
   supabase config push --remote=PROJECT --workdir server
   ```

   They do three things:
   - They allow anonymous sign-ins. The first report from a phone quietly creates one. That is how each phone counts once, without an account.
   - They turn off sign-in by email, which Karga does not use.
   - They keep "Max rows" at 1000. The app counts on that number to know when it has every price in an area.

5. **Run the security check.**

   ```sh
   supabase db advisors --remote=PROJECT
   ```

   Four warnings are expected. Three say that anyone can read stations, prices and price history. One says that signed-in phones can call `report_price`.
   Look into anything else.

6. **Save the address and the public key** in `server/live.json`, which git ignores.
   `supabase projects api-keys --remote=PROJECT` lists the keys. The right one starts with `sb_publishable_`.

   ```json
   { "KARGA_URL": "https://PROJECT.supabase.co", "KARGA_KEY": "sb_publishable_..." }
   ```

7. **Build the app** with it:

   ```sh
   flutter build apk --release --dart-define-from-file=server/live.json
   ```

   For Google Play, use `flutter build appbundle` with the same option.

To test the server with pretend phones, set `KARGA_URL` and `KARGA_KEY` and run `node server/phones_test.mjs`.
It leaves made-up prices and 23 anonymous sign-ins behind, so only do this before anyone uses the server, and delete them afterwards.

> [!CAUTION]
> Never put the secret key (`sb_secret_...`) or the database password in the app, in this repository or in a chat.
> Anyone can take an app apart and read what is inside. The publishable key is made for that, the secret one is not.

Free projects pause after about a week without use. Move to a paid plan before people rely on it.

What the publishable key can do is decided in `server/schema.sql`. Everyone may read stations, prices and price history.
Nobody may read who reported what, and the only way to add a price is the function `report_price`, which checks it first.

## Sign it for Google Play

Google Play needs a file signed with your own key. Do this once.

1. **Make a key,** in a folder outside the project:

   ```sh
   keytool -genkey -v -keystore /path/to/karga-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. **Tell the build about it.** Create `android/key.properties`:

   ```properties
   storePassword=your-password
   keyPassword=your-password
   keyAlias=upload
   storeFile=/path/to/karga-upload.jks
   ```

3. **Use it** in `android/app/build.gradle.kts`. Add this as the first line of the file:

   ```kotlin
   import java.util.Properties
   ```

   Add these lines between the `plugins { }` block and the `android { }` block:

   ```kotlin
   val keyFile = rootProject.file("key.properties")
   val keys = Properties().apply { if (keyFile.exists()) keyFile.inputStream().use { load(it) } }
   ```

   Then replace the `buildTypes` block inside `android { }` with this:

   ```kotlin
   signingConfigs {
       if (keyFile.exists()) {
           create("release") {
               storeFile = file(keys.getProperty("storeFile"))
               storePassword = keys.getProperty("storePassword")
               keyAlias = keys.getProperty("keyAlias")
               keyPassword = keys.getProperty("keyPassword")
           }
       }
   }

   buildTypes {
       release {
           // Without a key of your own, the debug key, so anyone can still build it.
           signingConfig = signingConfigs.getByName(if (keyFile.exists()) "release" else "debug")
       }
   }
   ```

4. **Build the bundle** with `flutter build appbundle` and the two values from the section above. It ends up in `build/app/outputs/bundle/release/app-release.aab`.

> [!CAUTION]
> Never commit the key or `key.properties`. Git already ignores both. Keep a copy of the key and its password somewhere safe.

An app signed with a new key does not install over one signed with the debug key. Remove the old one from the phone first.

Flutter's own page covers the rest: [Build and release an Android app](https://docs.flutter.dev/deployment/android).
Raise `version` in `pubspec.yaml` for every upload. The number after the `+` must always go up.

## iPhone

The project has an iPhone version, but it has **never been built or tried**. Expect to fix things. The map, the list, the tank and logging prices share
their code with Android. The parts below need attention.

You need a Mac with Xcode, and an Apple developer account to put it on the App Store. The project is set to iOS 15.0 and newer.

```sh
flutter pub get
open ios/Runner.xcworkspace     # choose your team and your own bundle identifier under Signing
flutter run
```

Known gaps:

- **Alerts.** The `geolocator` package hands out one shared stream of positions. The alerts would get the settings of the open app, without
  background use, and so stop when the screen turns off. Android does not have this problem, because its alerts run in a service of their own.
- **iCloud backup.** It may include the app's settings, although the app says that tank details stay on the phone. Leave them out of the backup, or change
  that sentence in the texts. On Android, the backup is off (`android/app/src/main/AndroidManifest.xml` and `res/xml/keep_on_phone.xml`).
- **Anonymous sign-in.** If a backup copies it to a second phone, two phones count as one driver.

## Refresh the station list

The list comes from OpenStreetMap. The app reads `assets/data/stations.tsv` and the server gets the same stations from `server/stations.csv`. One script writes both.

1. Download the gas stations. The query is also at the top of `tool/build_stations.py`:

   ```sh
   curl -A "station-list/1.0" https://overpass-api.de/api/interpreter -o tool/osm/stations.json --data-urlencode \
     'data=[out:json][timeout:120];area["ISO3166-1"="PH"][admin_level=2]->.a;nwr["amenity"="fuel"](area.a);out center tags;'
   ```

2. Download the place names, if you like. They are used for stations without a street, as in "near North Fairview":

   ```sh
   python3 tool/fetch_places.py
   ```

3. Build the lists:

   ```sh
   python3 tool/build_stations.py
   ```

   It prints how many stations it found, and the most common brands.

For a server that is already running, import the new `stations.csv` into a table of its own and copy it over, because the import does not replace existing rows:

```sql
create table public.stations_new (like public.stations including all);
alter table public.stations_new enable row level security;
-- Import server/stations.csv into stations_new in the table editor, then run the rest.
insert into public.stations select * from public.stations_new
  on conflict (id) do update set brand = excluded.brand, place = excluded.place, lat = excluded.lat, lon = excluded.lon;
drop table public.stations_new;
```

Leave closed stations in the server's table if they have reports. The reports point to them.

The station list is under the [Open Database License](https://opendatacommons.org/licenses/odbl/). If you change it and share it, keep that license and the credit to OpenStreetMap contributors.

## Make it your own

| To change | Look in |
|---|---|
| Colors, light and dark | `lib/ui/tint.dart`. The map uses them too, through `lib/ui/map_style.dart` |
| The yellow rings on the map, the color of an alert | `_ring` in `lib/screens/home_screen.dart`, `_alert` in `lib/ride/ride_engine.dart` |
| Text sizes and weights | `Txt` in `lib/ui/tint.dart` |
| Units, dates, "1 driver" and "2 drivers" | `lib/ui/words.dart` |
| Other words in the app | The page they are on, in `lib/screens/` |
| Terms, privacy policy, help and credits | The Markdown files in `assets/text/` |
| Vehicles and tank sizes | `motorcycles` and `cars` in `lib/data/settings.dart` |
| Peso amounts to choose from | `_Budgets` in `lib/screens/tank_screen.dart` |
| Alert distances and when it stays quiet | `_AlertDistance` in `lib/screens/ride_screen.dart`, `lib/ride/ride_watcher.dart` |
| Links and version shown in Settings | `lib/data/about.dart` |

**App name and icon.** The name is `android:label` in `android/app/src/main/AndroidManifest.xml` and `CFBundleDisplayName` in `ios/Runner/Info.plist`.
The icon for Android 8 and newer is `android/app/src/main/res/drawable/ic_launcher_foreground.xml`. `tool/build_icons.sh` draws the others and needs
`rsvg-convert` and `ffmpeg`. The sign that fills the screen when the app opens is `paintLogo` in `lib/ui/liquid.dart`.

**App ID.** To publish your own version, change `applicationId` in `android/app/build.gradle.kts`, and the bundle identifier in Xcode. Leave `namespace` as it is. The code uses that name.

Two rules keep the design readable: yellow is only for the cheapest price, and a bold number always means that more drivers agree.
Before you use either for something else, read [How it works](how-it-works.md#design-rules).

## Another country

Karga is made for the Philippines, but most of that sits in a few places.

| What | Where |
|---|---|
| Station query | `PH` in the download command above. Also change the note at the top of `tool/build_stations.py` |
| Area for place names | `TILES` in `tool/fetch_places.py`: south, west, north, east |
| Brand names | `BRANDS` in `tool/build_stations.py`: other spellings on the left, the name to show on the right |
| Distance on the ground | `107500` in `tool/build_stations.py`, twice. It is the length of one degree of longitude in meters: 111320 times the cosine of the latitude |
| Where the map starts | `manila` in `lib/app_state.dart` |
| When prices change | `lastPriceChange` in `lib/data/prices.dart` and `last_price_change` in `server/schema.sql`. Both hold the day, the hour and the time zone. The words "Tuesday's price change" are in `lib/screens/home_screen.dart` |
| Fuels | `Fuel` in `lib/data/prices.dart`. Their order is stored as a number, 0 to 4, and `report_price` in `server/schema.sql` refuses any other |
| Currency sign | `Pesos` in `lib/ui/tint.dart`, and `₱` in the texts of `home_screen.dart`, `station_screen.dart`, `log_screen.dart` and `tank_screen.dart` in `lib/screens/`, and `ride_control.dart` and `ride_engine.dart` in `lib/ride/`. Screen readers hear "pesos per liter" from `log_screen.dart` |
| Allowed prices, 20 to 200 | The button at the end of `lib/screens/log_screen.dart` and `report_price` in `server/schema.sql` |
| "Check the number" warning | `odd` in `lib/screens/log_screen.dart`: below 40, above 120, or more than 8 away from the last report |
| A lone price too good to be true | `cheapestOf` in `lib/data/prices.dart`: 5 below the middle price nearby |
| Sample prices | `_base` and `_lift` in `lib/data/price_source.dart` |
| Peso amounts to spend | `_Budgets` and `_problem` in `lib/screens/tank_screen.dart` |
| Vehicles | `lib/data/settings.dart` |

**Watch the four digits.** A price is typed as two digits, a point and two digits, and the database stores two decimals. Countries with prices like 1.859 or 15,000
need a different way to type them in `lib/screens/log_screen.dart`, another number type in `server/schema.sql`, and other rounding wherever the code says `toStringAsFixed(2)`.

Then rebuild the station list, run all tests and fix the ones that expect Manila or pesos. The terms and the privacy policy also name Philippine laws. They need a new version for your country, not only a translation.

## Before a public launch

**Texts and law**

- [ ] Put the maker's name and a contact address in the terms and the privacy policy.
- [ ] Have both texts reviewed by a lawyer. They are drafts. The privacy policy has to fit the Philippine Data Privacy Act (RA 10173).
- [ ] Put the privacy policy on a web page. Google Play asks for its address.

**Server and data**

- [ ] Decide how long reports are kept, write it in the privacy policy and delete older ones. The rules only read reports from the current price week,
      and those of the last hour for the limit of 30. Nothing is deleted by itself today.
- [ ] Make it possible to delete someone's reports from the server. The app cannot do that yet. "Delete my data" removes the anonymous sign-in from the phone,
      and after that nobody can tell which reports were theirs. So the server has to be asked first.
- [ ] Raise the limit for anonymous sign-ins in `server/supabase/config.jsonc` from 100 to about 1000 an hour, and push it.
      The limit is per internet address, and mobile networks put many phones behind one address.
- [ ] Move Supabase to a paid plan, so it does not pause. Look at the backup settings too.
- [ ] Read the [terms of OpenFreeMap](https://openfreemap.org/tos/). The map tiles are free, but come without any guarantee. For many users, look at hosting them yourself or paying for a service. The addresses are in `lib/ui/map_style.dart`.

**Phones**

- [ ] Test on real Android phones, also old and cheap ones, and on a phone from a brand that closes apps in the background.
- [ ] Test the alerts on a real trip, with another navigation app running.
- [ ] Measure how much battery the app uses, with and without low battery mode.
- [ ] Build and test the iPhone version, or say clearly that there is none.

**Google Play**

- [ ] Sign the app with your own key.
- [ ] Fill in the declaration for the location service that the alerts use. Google asks for a short video of it. The app does not ask for location "all the time".
- [ ] Fill in the data safety form so that it matches the privacy policy.
