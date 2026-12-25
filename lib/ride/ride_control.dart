import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' hide NotificationVisibility;
import 'package:geolocator/geolocator.dart';

import '../data/stations.dart';
import '../ui/words.dart';
import 'ride_engine.dart';

/// Android starts the riding service here, in its own isolate.
@pragma('vm:entry-point')
void rideServiceMain() => FlutterForegroundTask.setTaskHandler(_RideService());

class _RideService extends TaskHandler {
  late final _engine = RideEngine(onStatus: _show);
  String _title = '', _text = '';

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    await notifications.initialize(settings: notificationSettings);
    await _engine.start();
  }

  void _show(RideStatus s, StationBook book) {
    FlutterForegroundTask.sendDataToMain(s.toJson());
    final station = s.stationId == null ? null : book[s.stationId!];
    final title = station == null ? 'Gas alerts are on' : 'Cheapest near you: ₱${s.price.toStringAsFixed(2)}';
    final text = station != null
        ? '${station.title}, ${distance(s.meters)}'
        : !s.found
        ? 'Finding your location'
        : s.offline
        ? 'No signal. Trying again.'
        : 'No prices from this week near you yet';
    if (title == _title && text == _text) return;
    _title = title;
    _text = text;
    FlutterForegroundTask.updateService(notificationTitle: title, notificationText: text);
  }

  @override
  void onRepeatEvent(DateTime timestamp) => _engine.tick();

  @override
  void onReceiveData(Object data) => _engine.reload();

  @override
  void onNotificationButtonPressed(String id) => FlutterForegroundTask.stopService();

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _engine.stop();
    FlutterForegroundTask.sendDataToMain('stopped');
  }
}

enum RideStart { started, noLocation, failed }

/// Turns riding alerts on and off, and hears from them while the app is open.
class RideControl extends ChangeNotifier {
  bool on = false;
  RideStatus? status;
  RideEngine? _inApp; // iPhone only

  Future<void> init() async {
    FlutterForegroundTask.addTaskDataCallback(_heard);
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'riding',
        channelName: 'Gas alerts are on',
        channelDescription: 'Shows the cheapest station near you while riding.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
        visibility: NotificationVisibility.VISIBILITY_PUBLIC,
      ),
      iosNotificationOptions: const IOSNotificationOptions(showNotification: false, playSound: false),
      foregroundTaskOptions: ForegroundTaskOptions(eventAction: ForegroundTaskEventAction.repeat(120000), allowWakeLock: true),
    );
    if (Platform.isAndroid && await FlutterForegroundTask.isRunningService) {
      on = true;
      reload();
      notifyListeners();
    }
  }

  void _heard(Object data) {
    if (data == 'stopped') {
      on = false;
      status = null;
    } else if (data is Map) {
      on = true;
      status = RideStatus.fromJson(data);
    }
    notifyListeners();
  }

  /// Call after the rider has read what the location is used for.
  Future<RideStart> start() async {
    if (on) return RideStart.started;
    var allowed = await Geolocator.checkPermission();
    if (allowed == LocationPermission.denied) allowed = await Geolocator.requestPermission();
    if (allowed != LocationPermission.whileInUse && allowed != LocationPermission.always) return RideStart.noLocation;
    if (!await Geolocator.isLocationServiceEnabled()) return RideStart.noLocation;

    if (Platform.isAndroid) {
      await FlutterForegroundTask.requestNotificationPermission();
      final r = await FlutterForegroundTask.startService(
        serviceId: 1,
        serviceTypes: const [ForegroundServiceTypes.location],
        notificationTitle: 'Gas alerts are on',
        notificationText: 'Finding your location',
        notificationIcon: const NotificationIcon(metaDataName: 'ph.karga.app.NOTIFICATION_ICON'),
        notificationButtons: const [NotificationButton(id: 'stop', text: 'Stop')],
        callback: rideServiceMain,
      );
      if (r is! ServiceRequestSuccess) return RideStart.failed;
    } else {
      await notifications.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, sound: true);
      _inApp = RideEngine(
        onStatus: (s, _) {
          status = s;
          notifyListeners();
        },
      );
      await _inApp!.start();
    }
    on = true;
    notifyListeners();
    return RideStart.started;
  }

  Future<void> stop() async {
    if (Platform.isAndroid) {
      await FlutterForegroundTask.stopService();
    } else {
      await _inApp?.stop();
      _inApp = null;
    }
    on = false;
    status = null;
    notifyListeners();
  }

  /// Tell the watcher about new settings or a fresh report.
  void reload() {
    if (!Platform.isAndroid) {
      _inApp?.reload();
    } else {
      FlutterForegroundTask.sendDataToTask('reload');
    }
  }
}

final ride = RideControl();
