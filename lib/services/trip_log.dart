import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'car_link.dart';
import 'drive_tracker.dart';
import 'route_path.dart';
import 'route_store.dart';
import 'settings.dart';

/// One saved drive.
class Trip {
  Trip({
    required this.start,
    required this.end,
    this.km = 0,
    this.seconds = 0,
    this.maxKmh = 0,
    this.liters = 0,
    this.evKm = 0,
    this.fromLat,
    this.fromLng,
    this.toLat,
    this.toLng,
    this.brakes = 0,
    this.accels = 0,
    this.speedingSec = 0,
    this.idleSec = 0,
    this.score,
  });

  DateTime start, end;
  double km;

  /// Finds the drive's route in [RouteStore].
  int get id => start.millisecondsSinceEpoch;

  /// Time spent moving.
  int seconds;
  double maxKmh;

  /// Fuel used (from the OBD adapter; 0 when unknown).
  double liters;

  /// Distance driven on the battery alone (hybrids).
  double evKm;
  double? fromLat, fromLng, toLat, toLng;

  /// Harsh braking and hard acceleration events.
  int brakes, accels;

  /// Seconds over the limit, and with the engine running while stopped.
  int speedingSec, idleSec;

  /// 0-100, set when the drive ends (null for drives saved before scoring).
  int? score;

  double get avgKmh => seconds < 30 ? 0 : km / (seconds / 3600);
  double? get kmL => liters < 0.05 ? null : km / liters;

  Map<String, Object?> toJson() => {
    's': start.millisecondsSinceEpoch,
    'e': end.millisecondsSinceEpoch,
    'km': km,
    'sec': seconds,
    'max': maxKmh,
    'l': liters,
    'ev': evKm,
    'fa': fromLat,
    'fo': fromLng,
    'ta': toLat,
    'to': toLng,
    'hb': brakes,
    'ha': accels,
    'sp': speedingSec,
    'id': idleSec,
    'sc': score,
  };

  factory Trip.fromJson(Map<String, dynamic> m) {
    double? d(String k) => (m[k] as num?)?.toDouble();
    return Trip(
      start: DateTime.fromMillisecondsSinceEpoch((m['s'] as num).toInt()),
      end: DateTime.fromMillisecondsSinceEpoch((m['e'] as num).toInt()),
      km: d('km') ?? 0,
      seconds: (m['sec'] as num?)?.toInt() ?? 0,
      maxKmh: d('max') ?? 0,
      liters: d('l') ?? 0,
      evKm: d('ev') ?? 0,
      fromLat: d('fa'),
      fromLng: d('fo'),
      toLat: d('ta'),
      toLng: d('to'),
      brakes: (m['hb'] as num?)?.toInt() ?? 0,
      accels: (m['ha'] as num?)?.toInt() ?? 0,
      speedingSec: (m['sp'] as num?)?.toInt() ?? 0,
      idleSec: (m['id'] as num?)?.toInt() ?? 0,
      score: (m['sc'] as num?)?.toInt(),
    );
  }
}

/// 0-100 for a drive: harsh braking, hard starts, time over the limit and
/// idling cost points.
int driveScore(Trip t) {
  final moving = t.seconds < 60 ? 60 : t.seconds;
  final speedingShare = t.speedingSec / moving;
  final penalty =
      t.brakes * 4 +
      t.accels * 3 +
      (speedingShare * 150).clamp(0, 30) +
      (t.idleSec / 60 * 0.5).clamp(0, 10);
  return (100 - penalty).round().clamp(0, 100);
}

/// One short tip about what cost the most points.
String driveTip(Trip t) {
  final speedMin = (t.speedingSec / 60).round();
  final idleMin = (t.idleSec / 60).round();
  final costs = <(double, String)>[
    (
      t.brakes * 4.0,
      '${t.brakes} harsh brake${t.brakes == 1 ? '' : 's'}. Look further ahead '
          'and ease off earlier; it also charges the hybrid battery better.',
    ),
    (
      t.accels * 3.0,
      '${t.accels} hard start${t.accels == 1 ? '' : 's'}. Gentle starts keep '
          'the car in EV mode longer and save fuel.',
    ),
    (
      (t.speedingSec / (t.seconds < 60 ? 60 : t.seconds) * 150)
          .clamp(0, 30)
          .toDouble(),
      'Over the limit for $speedMin min. Steady speeds use less fuel too.',
    ),
    (
      (t.idleSec / 60 * 0.5).clamp(0, 10).toDouble(),
      'Engine ran $idleMin min while stopped.',
    ),
  ]..sort((a, b) => b.$1.compareTo(a.$1));
  if (costs.first.$1 < 2) return 'Smooth, steady drive. Nicely done!';
  return costs.first.$2;
}

enum ExpenseKind {
  service('Service'),
  repair('Repairs'),
  tyres('Tyres'),
  insurance('Insurance'),
  licence('Licence & tests'),
  toll('Tolls'),
  parking('Parking'),
  wash('Car wash'),
  other('Other');

  const ExpenseKind(this.label);
  final String label;
}

/// A car cost other than fuel.
class Expense {
  const Expense({
    required this.date,
    required this.kind,
    required this.amount,
    this.note = '',
  });

  final DateTime date;
  final ExpenseKind kind;
  final double amount;
  final String note;

  Map<String, Object?> toJson() => {
    'd': date.millisecondsSinceEpoch,
    'k': kind.name,
    'a': amount,
    'n': note,
  };

  factory Expense.fromJson(Map<String, dynamic> m) => Expense(
    date: DateTime.fromMillisecondsSinceEpoch((m['d'] as num).toInt()),
    kind: ExpenseKind.values.firstWhere(
      (k) => k.name == m['k'],
      orElse: () => ExpenseKind.other,
    ),
    amount: (m['a'] as num).toDouble(),
    note: m['n'] as String? ?? '',
  );
}

/// One fill-up.
class Refuel {
  const Refuel({
    required this.date,
    required this.liters,
    required this.cost,
    this.odometer,
    this.full = true,
  });

  final DateTime date;
  final double liters;

  /// Amount paid (LKR).
  final double cost;
  final double? odometer;

  /// Filled to the top (needed to work out real km/L).
  final bool full;

  double get pricePerLiter => liters <= 0 ? 0 : cost / liters;

  Map<String, Object?> toJson() => {
    'd': date.millisecondsSinceEpoch,
    'l': liters,
    'c': cost,
    'o': odometer,
    'f': full,
  };

  factory Refuel.fromJson(Map<String, dynamic> m) => Refuel(
    date: DateTime.fromMillisecondsSinceEpoch((m['d'] as num).toInt()),
    liters: (m['l'] as num).toDouble(),
    cost: (m['c'] as num).toDouble(),
    odometer: (m['o'] as num?)?.toDouble(),
    full: m['f'] != false,
  );
}

/// Where the car was left.
class ParkedSpot {
  const ParkedSpot(this.lat, this.lng, this.time);

  final double lat, lng;
  final DateTime time;

  Map<String, Object?> toJson() => {
    'lat': lat,
    'lng': lng,
    't': time.millisecondsSinceEpoch,
  };

  factory ParkedSpot.fromJson(Map<String, dynamic> m) => ParkedSpot(
    (m['lat'] as num).toDouble(),
    (m['lng'] as num).toDouble(),
    DateTime.fromMillisecondsSinceEpoch((m['t'] as num).toInt()),
  );
}

/// Real km/L and cost from full-tank fill-ups (pure, for tests).
({double? kmL, double? costPerKm, double km}) fuelEconomy(List<Refuel> fills) {
  final sorted = [...fills]..sort((a, b) => a.date.compareTo(b.date));
  Refuel? firstFull;
  var liters = 0.0, cost = 0.0, km = 0.0;
  var pendingL = 0.0, pendingC = 0.0;
  for (final f in sorted) {
    if (firstFull == null) {
      if (f.full && f.odometer != null) firstFull = f;
      continue;
    }
    pendingL += f.liters;
    pendingC += f.cost;
    if (f.full && f.odometer != null) {
      final d = f.odometer! - firstFull.odometer!;
      if (d > 0) {
        km += d;
        liters += pendingL;
        cost += pendingC;
      }
      pendingL = 0;
      pendingC = 0;
      firstFull = f;
    }
  }
  if (km <= 0 || liters <= 0) return (kmL: null, costPerKm: null, km: 0);
  return (kmL: km / liters, costPerKm: cost / km, km: km);
}

/// Saves every drive, fill-ups and where the car was parked.
class TripLog extends ChangeNotifier {
  TripLog._();

  static final instance = TripLog._();

  static const _maxTrips = 300;

  final List<Trip> trips = [];
  final List<Refuel> refuels = [];
  final List<Expense> expenses = [];
  ParkedSpot? parked;

  /// The drive that just ended (for the score notice).
  final lastFinished = ValueNotifier<Trip?>(null);
  DateTime? _lastTick, _lastEvent;

  /// The drive in progress, if any.
  Trip? current;
  RouteRecorder _route = RouteRecorder();

  /// The road driven so far in [current].
  List<GeoPoint> get currentRoute => _route.points;
  DateTime? _lastMoving;
  double _lastTripKm = 0, _lastLiters = 0;
  int _lastSeconds = 0;
  bool _wasMoving = false;
  Timer? _saveTimer;

  AppSettings get _s => AppSettings.instance;

  void start() {
    load();
    // A drive still open from last time means the power went off mid-drive.
    final raw = _s.raw('tripCurrent');
    if (raw != null && raw.isNotEmpty) {
      try {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        current = Trip.fromJson(m);
        _route = RouteRecorder(m['route'] as String? ?? '');
        finish();
      } catch (_) {}
    }
    final d = DriveTracker.instance;
    _lastTripKm = d.tripKm;
    _lastSeconds = d.driveTime.inSeconds;
    _lastLiters = CarLink.instance.tripLiters;
    d.addListener(_onDrive);
    _saveTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _saveCurrent(),
    );
  }

  /// Reads saved drives, fill-ups and the parking spot.
  void load() {
    trips.clear();
    refuels.clear();
    expenses.clear();
    try {
      for (final m in jsonDecode(_s.raw('trips') ?? '[]') as List) {
        trips.add(Trip.fromJson(m as Map<String, dynamic>));
      }
      for (final m in jsonDecode(_s.raw('refuels') ?? '[]') as List) {
        refuels.add(Refuel.fromJson(m as Map<String, dynamic>));
      }
      for (final m in jsonDecode(_s.raw('expenses') ?? '[]') as List) {
        expenses.add(Expense.fromJson(m as Map<String, dynamic>));
      }
      final p = _s.raw('parked');
      if (p != null && p.isNotEmpty) {
        parked = ParkedSpot.fromJson(jsonDecode(p) as Map<String, dynamic>);
      }
    } catch (_) {}
    refuels.sort((a, b) => b.date.compareTo(a.date));
    expenses.sort((a, b) => b.date.compareTo(a.date));
  }

  /// After a backup was restored: show its drives, and don't write the old
  /// ones over them at the end of the next drive.
  void reload() {
    parked = null;
    load();
    notifyListeners();
  }

  void _onDrive() {
    final d = DriveTracker.instance;
    final link = CarLink.instance;
    final now = DateTime.now();

    // Changes since last time; a reset (car start) starts again from zero.
    var dKm = d.tripKm - _lastTripKm;
    if (dKm < 0) dKm = d.tripKm;
    var dSec = d.driveTime.inSeconds - _lastSeconds;
    if (dSec < 0) dSec = d.driveTime.inSeconds;
    var dL = link.tripLiters - _lastLiters;
    if (dL < 0) dL = link.tripLiters;
    _lastTripKm = d.tripKm;
    _lastSeconds = d.driveTime.inSeconds;
    _lastLiters = link.tripLiters;

    final moving = d.speedKmh >= 5;
    if (moving) _lastMoving = now;
    if (moving && current == null) {
      final p = d.lastPosition;
      current = Trip(
        start: now,
        end: now,
        fromLat: p?.latitude,
        fromLng: p?.longitude,
      );
      _route = RouteRecorder();
      notifyListeners();
    }
    final c = current;
    if (c != null) {
      c.km += dKm;
      c.seconds += dSec;
      c.liters += dL;
      if (link.evMode) c.evKm += dKm;
      if (d.speedKmh > c.maxKmh) c.maxKmh = d.speedKmh;
      if (moving) c.end = now;
      final p = d.lastPosition;
      if (p != null) {
        // GPS may come a little after the car starts moving.
        c.fromLat ??= p.latitude;
        c.fromLng ??= p.longitude;
        // Kept up to date: the power often goes off before the drive ends.
        c.toLat = p.latitude;
        c.toLng = p.longitude;
        _route.add(p.latitude, p.longitude, p.accuracy, p.timestamp);
      }
      _score(c, now);
    }
    _lastTick = now;

    // Stopped after moving: remember where.
    if (_wasMoving && d.speedKmh < 2) {
      final p = d.lastPosition;
      if (p != null) _setParked(ParkedSpot(p.latitude, p.longitude, now));
      _saveCurrent(); // the ignition may be switched off next
    }
    if (moving) _wasMoving = true;
    if (d.speedKmh < 2) _wasMoving = false;

    // Parked for 3 minutes: the drive is over.
    if (c != null &&
        !moving &&
        _lastMoving != null &&
        now.difference(_lastMoving!) > const Duration(minutes: 3)) {
      finish();
    }
  }

  /// Counts what the driving score is made of.
  void _score(Trip c, DateTime now) {
    final d = DriveTracker.instance;
    final last = _lastTick;
    final dt = last == null ? 0 : now.difference(last).inMilliseconds / 1000;
    final step = dt > 5 ? 0 : dt; // skip gaps (app paused)
    final quiet =
        _lastEvent == null ||
        now.difference(_lastEvent!) > const Duration(seconds: 4);
    if (quiet) {
      if (d.accelKmhS <= -12) {
        c.brakes++;
        _lastEvent = now;
      } else if (d.accelKmhS >= 11 && d.speedKmh > 5) {
        c.accels++;
        _lastEvent = now;
      }
    }
    final limit = d.activeLimit;
    if (limit > 0 && d.speedKmh > limit + _s.limitMargin) {
      c.speedingSec += step.round();
    }
    final rpm = CarLink.instance.rpm;
    if (d.speedKmh < 2 && rpm != null && rpm > 0) c.idleSec += step.round();
  }

  void _setParked(ParkedSpot p) {
    parked = p;
    _s.setRaw('parked', jsonEncode(p.toJson()), notify: false);
    notifyListeners();
  }

  /// Saves the current GPS position as the parking spot.
  bool parkHere() {
    final p = DriveTracker.instance.lastPosition;
    if (p == null) return false;
    _setParked(ParkedSpot(p.latitude, p.longitude, DateTime.now()));
    return true;
  }

  void _saveCurrent() {
    final c = current;
    _s.setRaw(
      'tripCurrent',
      c == null ? '' : jsonEncode({...c.toJson(), 'route': _route.encode()}),
      notify: false,
    );
  }

  /// Ends the drive in progress and saves it (very short ones are dropped).
  void finish() {
    final c = current;
    current = null;
    _lastMoving = null;
    if (c != null && c.km >= 0.3) {
      final p = DriveTracker.instance.lastPosition;
      c.toLat ??= p?.latitude;
      c.toLng ??= p?.longitude;
      c.score = driveScore(c);
      trips.insert(0, c);
      if (_route.points.length > 1) RouteStore.save(c.id, _route.encode());
      if (trips.length > _maxTrips) {
        RouteStore.remove([for (final t in trips.skip(_maxTrips)) t.id]);
        trips.removeRange(_maxTrips, trips.length);
      }
      _saveTrips();
      lastFinished.value = c;
    }
    _route = RouteRecorder();
    _saveCurrent();
    notifyListeners();
  }

  void deleteTrip(Trip t) {
    trips.remove(t);
    RouteStore.remove([t.id]);
    _saveTrips();
    notifyListeners();
  }

  void clearTrips() {
    RouteStore.remove([for (final t in trips) t.id]);
    trips.clear();
    _saveTrips();
    notifyListeners();
  }

  void _saveTrips() => _s.setRaw(
    'trips',
    jsonEncode([for (final t in trips) t.toJson()]),
    notify: false,
  );

  void addRefuel(Refuel r) {
    refuels.add(r);
    refuels.sort((a, b) => b.date.compareTo(a.date));
    _saveRefuels();
    // Keep the odometer in step with what the pump receipt says.
    final o = r.odometer;
    if (o != null && o > (_s.odometerKm ?? 0)) _s.setOdometer(o);
    notifyListeners();
  }

  void deleteRefuel(Refuel r) {
    refuels.remove(r);
    _saveRefuels();
    notifyListeners();
  }

  void _saveRefuels() => _s.setRaw(
    'refuels',
    jsonEncode([for (final r in refuels) r.toJson()]),
    notify: false,
  );

  void addExpense(Expense e) {
    expenses.add(e);
    expenses.sort((a, b) => b.date.compareTo(a.date));
    _saveExpenses();
    notifyListeners();
  }

  void deleteExpense(Expense e) {
    expenses.remove(e);
    _saveExpenses();
    notifyListeners();
  }

  void _saveExpenses() => _s.setRaw(
    'expenses',
    jsonEncode([for (final e in expenses) e.toJson()]),
    notify: false,
  );

  bool _inMonth(DateTime d, DateTime m) =>
      d.year == m.year && d.month == m.month;

  /// Fuel plus other costs in the month of [month].
  double totalIn(DateTime month) =>
      spentIn(month) +
      expenses
          .where((e) => _inMonth(e.date, month))
          .fold(0.0, (a, e) => a + e.amount);

  /// Fuel plus other costs in [year].
  double totalInYear(int year) =>
      refuels
          .where((r) => r.date.year == year)
          .fold(0.0, (a, r) => a + r.cost) +
      expenses
          .where((e) => e.date.year == year)
          .fold(0.0, (a, e) => a + e.amount);

  /// Costs by kind for [year], biggest first ("Fuel" included).
  List<(String, double)> breakdown(int year) {
    final out = <String, double>{
      'Fuel': refuels
          .where((r) => r.date.year == year)
          .fold(0.0, (a, r) => a + r.cost),
    };
    for (final e in expenses.where((e) => e.date.year == year)) {
      out[e.kind.label] = (out[e.kind.label] ?? 0) + e.amount;
    }
    return [
      for (final e in out.entries)
        if (e.value > 0) (e.key, e.value),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
  }

  /// All running costs per km over the distance covered by fill-up
  /// odometer readings (null until there are two).
  double? get costPerKmAll {
    final odos = [
      for (final r in refuels)
        if (r.odometer != null) r,
    ]..sort((a, b) => a.date.compareTo(b.date));
    if (odos.length < 2) return null;
    final km = odos.last.odometer! - odos.first.odometer!;
    if (km <= 0) return null;
    final from = odos.first.date, to = odos.last.date;
    bool inside(DateTime d) => !d.isBefore(from) && !d.isAfter(to);
    final fuel = refuels
        .where((r) => inside(r.date) && r != odos.first)
        .fold(0.0, (a, r) => a + r.cost);
    final other = expenses
        .where((e) => inside(e.date))
        .fold(0.0, (a, e) => a + e.amount);
    return (fuel + other) / km;
  }

  /// Money spent on fuel in the month of [month].
  double spentIn(DateTime month) => refuels
      .where((r) => r.date.year == month.year && r.date.month == month.month)
      .fold(0.0, (a, r) => a + r.cost);

  /// Distance driven in the month of [month] (from saved drives).
  double kmIn(DateTime month) => trips
      .where((t) => t.start.year == month.year && t.start.month == month.month)
      .fold(0.0, (a, t) => a + t.km);

  ({double? kmL, double? costPerKm, double km}) get economy =>
      fuelEconomy(refuels);

  @override
  void dispose() {
    _saveTimer?.cancel();
    super.dispose();
  }
}
