import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'app_state.dart';
import 'data/price_source.dart';
import 'data/saver.dart';
import 'data/settings.dart';
import 'data/stations.dart';
import 'ride/ride_control.dart';
import 'ride/ride_engine.dart';
import 'screens/home_screen.dart';
import 'screens/setup_screen.dart';
import 'screens/station_screen.dart';
import 'ui/directions.dart';
import 'ui/dusk.dart';
import 'ui/liquid.dart';
import 'ui/motion.dart';
import 'ui/parts.dart';
import 'ui/tint.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterForegroundTask.initCommunicationPort();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  Lean.on();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const ['Sofia Sans'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final (book, settings, _) = await (StationBook.load(), Settings.load(), saver.watch(app: true)).wait;
  saver.always = settings.saveBattery;
  runApp(KargaApp(AppState(book: book, source: PriceSource.create(book), settings: settings)));
}

class KargaApp extends StatefulWidget {
  const KargaApp(this.state, {super.key});
  final AppState state;

  @override
  State<KargaApp> createState() => _KargaAppState();
}

class _KargaAppState extends State<KargaApp> {
  final _nav = GlobalKey<NavigatorState>(), _curtain = GlobalKey<CurtainState>();
  late final _life = AppLifecycleListener(
    onResume: () {
      unawaited(saver.read()); // it is often switched right over the open app
      if (_ready) unawaited(widget.state.resume());
    },
    onPause: widget.state.pause,
  );
  late bool _ready = widget.state.settings.ready;

  @override
  void initState() {
    super.initState();
    _life;
    saver.addListener(_saving);
    widget.state.addListener(_changed);
    unawaited(_startUp());
  }

  /// Says once why the app has gone quiet.
  void _saving() {
    final page = _nav.currentContext;
    if (saver.value && saver.byPhone && page != null) toast(page, 'Your phone is saving battery, so Karga saves it too.');
  }

  /// The driver deleted everything: back to the first questions.
  void _changed() {
    if (_ready && !widget.state.settings.ready) setState(() => _ready = false);
  }

  Future<void> _startUp() async {
    await ride.init();
    await notifications.initialize(settings: notificationSettings, onDidReceiveNotificationResponse: _openAlert);
    final launch = await notifications.getNotificationAppLaunchDetails();
    if (_ready) unawaited(widget.state.resume());
    if ((launch?.didNotificationLaunchApp ?? false) && launch!.notificationResponse != null) _openAlert(launch.notificationResponse!);
  }

  /// The rider tapped an alert: show the station, and directions if asked.
  void _openAlert(NotificationResponse r) {
    final station = widget.state.book[r.payload ?? ''];
    if (station == null) return;
    _nav.currentState
      ?..popUntil((route) => route.isFirst)
      ..push(GrowRoute<void>(builder: (_) => StationScreen(station: station), color: Tint.petrol));
    if (r.actionId == directionsAction) unawaited(openDirections(station, motorcycle: widget.state.settings.motorcycle));
  }

  @override
  void dispose() {
    saver.removeListener(_saving);
    widget.state.removeListener(_changed);
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    state: widget.state,
    child: ByLook(
      child: MaterialApp(
        title: 'Karga',
        navigatorKey: _nav,
        debugShowCheckedModeBanner: false,
        theme: Tint.day.theme(),
        darkTheme: Tint.night.theme(),
        // Dark status bar icons by day, light ones at night. The petrol screens ask for their own.
        builder: (context, child) => AnnotatedRegion(
          value: Tint.of(context).dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.6,
            child: StillWhenSaving(child: Curtain(key: _curtain, child: Dusk(child: child!))),
          ),
        ),
        home: _ready ? const HomeScreen() : SetupScreen(onDone: () => _curtain.currentState!.change(() => setState(() => _ready = true))),
      ),
    ),
  );
}
