import 'package:shared_preferences/shared_preferences.dart';

import 'prices.dart';

/// Tank sizes are from Philippine spec listings, checked December 2026.
class Vehicle {
  const Vehicle(this.name, this.tank, {this.motorcycle = false});
  final String name;
  final double tank;
  final bool motorcycle;
}

const motorcycles = [
  Vehicle('Honda Click', 5.5, motorcycle: true),
  Vehicle('Honda BeAT', 4, motorcycle: true),
  Vehicle('Yamaha Mio i125', 4.2, motorcycle: true),
  Vehicle('Yamaha Aerox', 5.5, motorcycle: true),
  Vehicle('Yamaha NMAX', 7.1, motorcycle: true),
  Vehicle('Honda PCX160', 8.1, motorcycle: true),
  Vehicle('Honda TMX125', 8.6, motorcycle: true),
];
const cars = [
  Vehicle('Toyota Vios', 42),
  Vehicle('Mitsubishi Mirage G4', 42),
  Vehicle('Toyota Wigo', 36),
  Vehicle('Nissan Almera', 35),
  Vehicle('Toyota Avanza', 43),
  Vehicle('Toyota Innova', 55),
];

/// Light or dark. [phone] goes with the phone's own setting.
enum Look { phone, day, night }

/// Everything the app remembers about this driver. It stays on the phone.
class Settings {
  Settings(this._store);

  final SharedPreferences _store;

  static Future<Settings> load() async {
    final store = await SharedPreferences.getInstance();
    await store.reload(); // the riding service runs apart from the app and must see its latest choices
    return Settings(store);
  }

  bool get ready => _store.getBool('ready') ?? false;
  Future<void> setReady() => _store.setBool('ready', true);

  Fuel get fuel => Fuel.values[(_store.getInt('fuel') ?? Fuel.premium.index).clamp(0, Fuel.values.length - 1)];
  set fuel(Fuel f) => _store.setInt('fuel', f.index);

  String get vehicle => _store.getString('vehicle') ?? '';
  bool get motorcycle => _store.getBool('motorcycle') ?? true;
  double get tank => _store.getDouble('tank') ?? 5.5;
  double get left => (_store.getDouble('left') ?? tank / 4).clamp(0, tank);

  void setVehicle(String name, double liters, {required bool motorcycle}) {
    final level = left / tank;
    _store.setString('vehicle', name);
    _store.setBool('motorcycle', motorcycle);
    _store.setDouble('tank', liters);
    left = _tenth(level * liters);
  }

  set left(double liters) => _store.setDouble('left', _tenth(liters.clamp(0, tank).toDouble()));

  /// Pesos to spend, or null to fill the tank.
  int? get budget => _store.getInt('budget');
  set budget(int? pesos) => pesos == null ? _store.remove('budget') : _store.setInt('budget', pesos);

  /// How close to the cheapest station a rider must be to get an alert.
  int get alertMeters => _store.getInt('alertMeters') ?? 500;
  set alertMeters(int m) => _store.setInt('alertMeters', m);

  Look get look => Look.values.asNameMap()[_store.getString('look')] ?? Look.phone;
  set look(Look l) => _store.setString('look', l.name);

  /// Save battery also when the phone does not.
  bool get saveBattery => _store.getBool('saveBattery') ?? false;
  set saveBattery(bool on) => _store.setBool('saveBattery', on);

  /// Clears all of the above, and with it this phone's reports and sign-in.
  Future<void> forget() => _store.clear();

  static double _tenth(double v) => (v * 10).roundToDouble() / 10;
}

/// What a driver gets for their money at one price.
class Purchase {
  const Purchase._({required this.liters, required this.pesos, required this.levelAfter, required this.overflows});

  final double liters, pesos;

  /// How full the tank ends up, from 0 to 1.
  final double levelAfter;

  /// The budget would buy more than fits.
  final bool overflows;

  factory Purchase.of({required double price, required double tank, required double left, int? budget}) {
    final room = ((tank - left) * 10).roundToDouble() / 10;
    if (budget == null) return Purchase._(liters: room, pesos: room * price, levelAfter: 1, overflows: false);
    final liters = budget / price;
    if (liters > room + 0.05) return Purchase._(liters: room, pesos: room * price, levelAfter: 1, overflows: true);
    return Purchase._(liters: liters, pesos: budget.toDouble(), levelAfter: ((left + liters) / tank).clamp(0, 1), overflows: false);
  }
}
