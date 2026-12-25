import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Whether to save battery: when the phone does (Battery Saver on Android, Low
/// Power Mode on iPhone), or [always] when the driver chose so in Settings.
///
/// The app and Android's riding service run apart, so each has its own [saver].
class Saver extends ValueNotifier<bool> {
  Saver() : super(false);
  final _battery = Battery();
  StreamSubscription<Object?>? _news, _switched;
  bool _phone = false, _always = false;

  /// The phone itself is saving battery.
  bool get byPhone => _phone;

  set always(bool on) {
    _always = on;
    value = _phone || _always;
  }

  /// Reads the phone now, and again whenever its battery reports something. An
  /// open Android [app] also hears the moment it is switched (`MainActivity.kt`).
  Future<void> watch({bool app = false}) {
    _news ??= _battery.onBatteryStateChanged.listen((_) => read(), onError: (_) {});
    if (app && defaultTargetPlatform == TargetPlatform.android) {
      _switched ??= const EventChannel('ph.karga.app/saver').receiveBroadcastStream().listen((_) => read(), onError: (_) {});
    }
    return read();
  }

  Future<void> read() async {
    try {
      _phone = await _battery.isInBatterySaveMode;
      value = _phone || _always;
    } catch (_) {
      // The phone does not say. Stay as we are.
    }
  }
}

final saver = Saver();
