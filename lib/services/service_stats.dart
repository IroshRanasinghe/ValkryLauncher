import 'trip_log.dart';

/// The sums behind the graphs on the Service screen (pure, for tests).

const _costKinds = {ExpenseKind.service, ExpenseKind.repair, ExpenseKind.tyres};

/// Calendar days from [a] to [b], whatever the clock changes in between.
int _daysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Days since the oldest saved drive, today included (0 with no drives).
int _daysLogged(List<Trip> trips, DateTime now) {
  var days = 0;
  for (final t in trips) {
    final d = _daysBetween(t.start, now) + 1;
    if (d > days) days = d;
  }
  return days;
}

/// Average distance a day over the last 30 days, or null until there is a
/// week of drives to judge by.
double? kmPerDay(List<Trip> trips, DateTime now) {
  final logged = _daysLogged(trips, now);
  if (logged < 7) return null;
  final days = logged < 30 ? logged : 30;
  var km = 0.0;
  for (final t in trips) {
    final ago = _daysBetween(t.start, now);
    if (ago >= 0 && ago < days) km += t.km;
  }
  return km <= 0 ? null : km / days;
}

/// When [leftKm] will be used up at [perDay], or null when that can't be
/// said (no pace yet, already overdue, or more than 10 years away).
DateTime? dueDate(double leftKm, double? perDay, DateTime now) {
  if (perDay == null || perDay <= 0 || leftKm <= 0) return null;
  final days = leftKm / perDay;
  if (days > 3650) return null;
  return DateTime(now.year, now.month, now.day + days.round());
}

/// Distance in each of the last [weeks] weeks, oldest first. The last one
/// ends today; `start` is the first day of each.
List<({DateTime start, double km})> weeklyKm(
  List<Trip> trips,
  DateTime now, {
  int weeks = 8,
}) {
  final km = List.filled(weeks, 0.0);
  for (final t in trips) {
    final ago = _daysBetween(t.start, now);
    if (ago >= 0 && ago < weeks * 7) km[weeks - 1 - ago ~/ 7] += t.km;
  }
  return [
    for (var i = 0; i < weeks; i++)
      (
        start: DateTime(now.year, now.month, now.day - (weeks - i) * 7 + 1),
        km: km[i],
      ),
  ];
}

/// Average of [weeklyKm], leaving out weeks before the oldest saved drive.
double averageWeekKm(List<Trip> trips, DateTime now, {int weeks = 8}) {
  final logged = (_daysLogged(trips, now) / 7).ceil();
  if (logged == 0) return 0;
  final total = weeklyKm(
    trips,
    now,
    weeks: weeks,
  ).fold(0.0, (a, w) => a + w.km);
  return total / (logged < weeks ? logged : weeks);
}

/// Service, repair and tyre costs for each month of [year].
List<double> monthlyServiceCosts(List<Expense> expenses, int year) {
  final out = List.filled(12, 0.0);
  for (final e in expenses) {
    if (e.date.year == year && _costKinds.contains(e.kind)) {
      out[e.date.month - 1] += e.amount;
    }
  }
  return out;
}
