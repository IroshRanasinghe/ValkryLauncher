import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/drive_notices.dart';
import '../services/fuel_range.dart';
import '../services/more_bridge.dart';
import '../services/place_names.dart';
import '../services/settings.dart';
import '../services/trip_log.dart';
import '../services/units.dart';
import '../widgets/dash_card.dart';
import '../widgets/trip_map.dart';
import 'fuel_qr_screen.dart';

enum TripsTab { trips, fuel, costs, parked }

/// Saved drives, fill-ups with real km/L and money spent, and where the
/// car is parked.
class TripsScreen extends StatefulWidget {
  const TripsScreen({super.key, this.tab = TripsTab.trips});

  final TripsTab tab;

  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  late TripsTab _tab = widget.tab;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // A portrait head unit is too narrow for the title, the tabs and the
    // close button on one line, so the tabs get a line of their own.
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;
    final tabs = SegmentedButton<TripsTab>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(
          value: TripsTab.trips,
          icon: Icon(Icons.route_rounded),
          label: Text('Trips'),
        ),
        ButtonSegment(
          value: TripsTab.fuel,
          icon: Icon(Icons.local_gas_station_rounded),
          label: Text('Fuel'),
        ),
        ButtonSegment(
          value: TripsTab.costs,
          icon: Icon(Icons.payments_rounded),
          label: Text('Costs'),
        ),
        ButtonSegment(
          value: TripsTab.parked,
          icon: Icon(Icons.local_parking_rounded),
          label: Text('Parked car'),
        ),
      ],
      selected: {_tab},
      onSelectionChanged: (v) => setState(() => _tab = v.first),
    );
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    'Trips & fuel',
                    style: t.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 24),
                  if (portrait)
                    const Spacer()
                  else ...[
                    const SizedBox(width: 24),
                    // Takes what the title and close button leave.
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: tabs,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  IconButton.filledTonal(
                    iconSize: 30,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              if (portrait) ...[
                const SizedBox(height: 12),
                SizedBox(width: double.infinity, child: tabs),
              ],
              const SizedBox(height: 14),
              Expanded(
                child: ListenableBuilder(
                  listenable: TripLog.instance,
                  builder: (context, _) => switch (_tab) {
                    TripsTab.trips => _TripsTab(),
                    TripsTab.fuel => _FuelTab(),
                    TripsTab.costs => _CostsTab(),
                    TripsTab.parked => _ParkedTab(),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _duration(int seconds) {
  final m = seconds ~/ 60;
  return m >= 60 ? '${m ~/ 60}h ${m % 60}m' : '$m min';
}

String _money(double v) => 'Rs ${NumberFormat('#,##0').format(v)}';

class _Big extends StatelessWidget {
  const _Big(this.label, this.value, {this.sub});

  final String label, value;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Expanded(
      child: DashCard(
        padding: 16,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardLabel(label),
              const SizedBox(height: 6),
              Text(
                value,
                style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              if (sub != null)
                Text(sub!, style: t.bodyMedium?.copyWith(color: muted)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Trips

class _TripsTab extends StatelessWidget {
  const _TripsTab();

  @override
  Widget build(BuildContext context) {
    final log = TripLog.instance;
    final now = DateTime.now();
    final month = log.trips.where(
      (t) => t.start.year == now.year && t.start.month == now.month,
    );
    final km = month.fold(0.0, (a, t) => a + t.km);
    final secs = month.fold(0, (a, t) => a + t.seconds);
    final ev = month.fold(0.0, (a, t) => a + t.evKm);
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final cur = log.current;
    final drives = [?cur, ...log.trips];
    return Column(
      children: [
        SizedBox(
          height: 112,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Big(
                'This month',
                Units.distance(km, digits: 0),
                sub: '${month.length} drives',
              ),
              const SizedBox(width: 12),
              _Big(
                'Time driving',
                _duration(secs),
                sub: _avgScore(month) == null
                    ? null
                    : 'Average score ${_avgScore(month)}',
              ),
              const SizedBox(width: 12),
              _Big(
                'Drive in progress',
                cur == null ? '—' : Units.distance(cur.km),
                sub: cur == null
                    ? 'Starts when you drive off'
                    : 'Since ${DateFormat('h:mm a').format(cur.start)}',
              ),
              if (ev > 0) ...[
                const SizedBox(width: 12),
                _Big(
                  'On battery',
                  '${(km == 0 ? 0 : ev * 100 / km).round()}%',
                  sub: '${Units.distance(ev, digits: 0)} EV',
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: drives.isEmpty
              ? Center(
                  child: Text(
                    'The places you go are saved here automatically.\n'
                    'A drive ends after 3 minutes parked.',
                    textAlign: TextAlign.center,
                    style: t.titleMedium?.copyWith(color: muted),
                  ),
                )
              : DashCard(
                  padding: 8,
                  child: ListenableBuilder(
                    listenable: PlaceNames.instance,
                    builder: (context, _) => ListView.separated(
                      itemCount: drives.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) => _PlaceRow(drives[i]),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

int? _avgScore(Iterable<Trip> trips) {
  final scored = [
    for (final t in trips)
      if (t.score != null) t.score!,
  ];
  if (scored.isEmpty) return null;
  return (scored.reduce((a, b) => a + b) / scored.length).round();
}

String _when(Trip t) {
  final time = DateFormat('h:mm a');
  final end = t == TripLog.instance.current ? 'now' : time.format(t.end);
  return '${DateFormat('EEE d MMM').format(t.start)}, '
      '${time.format(t.start)} – $end';
}

/// Where the drive went, or the date while the name isn't known.
String _placeTitle(Trip t) => t == TripLog.instance.current
    ? 'Driving now'
    : PlaceNames.instance.of(t.toLat, t.toLng) ?? _when(t);

/// "From Nugegoda · Wed 16 Dec, ...", without what the title already says.
String _placeDetails(Trip t) {
  final from = PlaceNames.instance.of(t.fromLat, t.fromLng);
  return [
    if (from != null) 'From $from',
    if (_placeTitle(t) != _when(t)) _when(t),
    Units.distance(t.km),
    _duration(t.seconds),
  ].join('  ·  ');
}

/// One place the driver went to. A tap shows the way there on the map.
class _PlaceRow extends StatelessWidget {
  const _PlaceRow(this.trip);

  final Trip trip;

  Future<void> _delete(BuildContext context) async {
    if (trip == TripLog.instance.current) return; // still driving
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this drive?'),
        content: Text('${_when(trip)} · ${Units.distance(trip.km)}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) TripLog.instance.deleteTrip(trip);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final score = trip.score;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      leading: Icon(Icons.place_rounded, color: accent, size: 36),
      title: Text(
        _placeTitle(trip),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        _placeDetails(trip),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: t.bodyLarge?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (score != null)
            Tooltip(
              message: driveTip(trip),
              child: CircleAvatar(
                radius: 20,
                backgroundColor: scoreColor(score),
                child: Text(
                  '$score',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right_rounded, size: 34),
        ],
      ),
      onLongPress: () => _delete(context),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => TripMapScreen(trip: trip)),
      ),
    );
  }
}

/// The path of one drive on the whole screen.
class TripMapScreen extends StatelessWidget {
  const TripMapScreen({super.key, required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final nav = AppSettings.instance.dockApp('nav');
    final t = Theme.of(context).textTheme;
    final lat = trip.toLat, lng = trip.toLng;
    Widget stat(String label, String value) => Padding(
      padding: const EdgeInsets.only(left: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(label, style: t.bodySmall),
        ],
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
              child: Row(
                children: [
                  Expanded(
                    child: ListenableBuilder(
                      listenable: PlaceNames.instance,
                      builder: (_, _) => Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _placeTitle(trip),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            _placeDetails(trip),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                  stat('average', Units.speed(trip.avgKmh)),
                  stat('top', Units.speed(trip.maxKmh)),
                  if (trip.evKm > 0 && trip.km > 0)
                    stat('EV', '${(trip.evKm * 100 / trip.km).round()}%'),
                  if (trip.kmL != null)
                    stat('economy', Units.economy(trip.kmL!)),
                  if (lat != null &&
                      lng != null &&
                      trip != TripLog.instance.current) ...[
                    const SizedBox(width: 20),
                    FilledButton.icon(
                      icon: const Icon(Icons.navigation_rounded),
                      label: const Text('Go there again'),
                      onPressed: () => More.showPlace(
                        lat,
                        lng,
                        label: 'End of drive',
                        package: nav == null || nav.startsWith('builtin:')
                            ? null
                            : nav,
                      ),
                    ),
                  ],
                  const SizedBox(width: 12),
                  IconButton.filledTonal(
                    iconSize: 30,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(child: TripMap(trip: trip)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Fuel

class _FuelTab extends StatelessWidget {
  const _FuelTab();

  @override
  Widget build(BuildContext context) {
    final log = TripLog.instance;
    final eco = log.economy;
    final now = DateTime.now();
    final last = DateTime(now.year, now.month - 1);
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final lastFill = log.refuels.firstOrNull;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 300,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Big(
                      'Range',
                      FuelRange.rangeKm == null
                          ? '—'
                          : Units.distance(FuelRange.rangeKm!, digits: 0),
                      sub: FuelRange.litersLeft == null
                          ? 'Add a full-tank fill-up'
                          : '${FuelRange.litersLeft!.$1.toStringAsFixed(0)} L left · '
                                '${eco.kmL == null ? 'est.' : Units.economy(eco.kmL!)}',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Big(
                      'This month',
                      _money(log.spentIn(now)),
                      sub: 'Last month ${_money(log.spentIn(last))}',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Big(
                      'Cost per ${Units.distanceUnit}',
                      eco.costPerKm == null
                          ? '—'
                          : 'Rs ${Units.perDistance(eco.costPerKm!).toStringAsFixed(1)}',
                      sub: lastFill == null
                          ? null
                          : 'Last price Rs ${lastFill.pricePerLiter.toStringAsFixed(0)}/L',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  textStyle: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add fill-up'),
                onPressed: () => showRefuelDialog(context),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  textStyle: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                icon: const Icon(Icons.qr_code_2_rounded),
                label: const Text('Fuel QR code'),
                onPressed: () => FuelQrScreen.open(context),
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: log.refuels.isEmpty
              ? Center(
                  child: Text(
                    'Add each fill-up with the litres and amount from the receipt.\n'
                    'Fill to the top twice and real ${Units.economyUnit} appears.',
                    textAlign: TextAlign.center,
                    style: t.titleMedium?.copyWith(color: muted),
                  ),
                )
              : DashCard(
                  padding: 8,
                  child: ListView.separated(
                    itemCount: log.refuels.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final r = log.refuels[i];
                      return ListTile(
                        leading: Icon(
                          Icons.local_gas_station_rounded,
                          color: accent,
                          size: 30,
                        ),
                        title: Text(
                          '${r.liters.toStringAsFixed(1)} L   ·   ${_money(r.cost)}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          [
                            DateFormat('EEE d MMM yyyy').format(r.date),
                            'Rs ${r.pricePerLiter.toStringAsFixed(0)}/L',
                            if (r.odometer != null)
                              Units.longDistance(r.odometer!),
                            r.full ? 'Full tank' : 'Part fill',
                          ].join('  ·  '),
                        ),
                        trailing: IconButton(
                          tooltip: 'Delete',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => log.deleteRefuel(r),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

Future<void> showRefuelDialog(BuildContext context) async {
  final s = AppSettings.instance;
  final liters = TextEditingController();
  final cost = TextEditingController();
  final odo = TextEditingController(
    text: s.odometerKm == null ? '' : Units.speedNumber(s.odometerKm!),
  );
  var full = true;
  final r = await showDialog<Refuel>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        Widget field(TextEditingController ctl, String label, String suffix) =>
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: ctl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(fontSize: 20),
                decoration: InputDecoration(
                  labelText: label,
                  suffixText: suffix,
                  border: const OutlineInputBorder(),
                ),
              ),
            );
        return AlertDialog(
          title: const Text('Add fill-up'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  field(liters, 'Litres', 'L'),
                  field(cost, 'Amount paid', 'Rs'),
                  field(odo, 'Odometer', Units.distanceUnit),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Filled to the top'),
                    subtitle: Text(
                      'Needed to work out real ${Units.economyUnit}',
                    ),
                    value: full,
                    onChanged: (v) => set(() => full = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final l = double.tryParse(liters.text.replaceAll(',', ''));
                final m = double.tryParse(cost.text.replaceAll(',', ''));
                if (l == null || m == null || l <= 0) return;
                Navigator.pop(
                  c,
                  Refuel(
                    date: DateTime.now(),
                    liters: l,
                    cost: m,
                    odometer: switch (double.tryParse(
                      odo.text.replaceAll(',', ''),
                    )) {
                      final v? => Units.toKm(v),
                      null => null,
                    },
                    full: full,
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    ),
  );
  if (r != null) TripLog.instance.addRefuel(r);
}

// ---------------------------------------------------------------------------
// Costs (everything other than fuel, plus totals)

IconData expenseIcon(ExpenseKind k) => switch (k) {
  ExpenseKind.service => Icons.build_rounded,
  ExpenseKind.repair => Icons.car_repair_rounded,
  ExpenseKind.tyres => Icons.tire_repair_rounded,
  ExpenseKind.insurance => Icons.verified_user_rounded,
  ExpenseKind.licence => Icons.receipt_long_rounded,
  ExpenseKind.toll => Icons.toll_rounded,
  ExpenseKind.parking => Icons.local_parking_rounded,
  ExpenseKind.wash => Icons.local_car_wash_rounded,
  ExpenseKind.other => Icons.more_horiz_rounded,
};

class _CostsTab extends StatelessWidget {
  const _CostsTab();

  @override
  Widget build(BuildContext context) {
    final log = TripLog.instance;
    final now = DateTime.now();
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final parts = log.breakdown(now.year);
    final top = parts.isEmpty ? 1.0 : parts.first.$2;
    final perKm = log.costPerKmAll;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 380,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 108,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Big(
                      'This month',
                      _money(log.totalIn(now)),
                      sub: 'All costs',
                    ),
                    const SizedBox(width: 10),
                    _Big(
                      'This year',
                      _money(log.totalInYear(now.year)),
                      sub: perKm == null
                          ? null
                          : 'Rs ${Units.perDistance(perKm).toStringAsFixed(1)} / ${Units.distanceUnit}',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: DashCard(
                  padding: 16,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CardLabel('Where it went · ${now.year}'),
                      const SizedBox(height: 8),
                      Expanded(
                        child: parts.isEmpty
                            ? Text(
                                'Nothing yet',
                                style: t.bodyLarge?.copyWith(color: muted),
                              )
                            : ListView(
                                children: [
                                  for (final p in parts)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  p.$1,
                                                  style: t.bodyLarge,
                                                ),
                                              ),
                                              Text(
                                                _money(p.$2),
                                                style: t.bodyLarge?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            child: LinearProgressIndicator(
                                              value: p.$2 / top,
                                              minHeight: 8,
                                              color: accent,
                                              backgroundColor: muted.withValues(
                                                alpha: 0.15,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  textStyle: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add a cost'),
                onPressed: () => showExpenseDialog(context),
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: log.expenses.isEmpty
              ? Center(
                  child: Text(
                    'Add service bills, repairs, tyres, insurance, tolls, parking…\n'
                    'Fuel comes from the Fuel tab.',
                    textAlign: TextAlign.center,
                    style: t.titleMedium?.copyWith(color: muted),
                  ),
                )
              : DashCard(
                  padding: 8,
                  child: ListView.separated(
                    itemCount: log.expenses.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final e = log.expenses[i];
                      return ListTile(
                        leading: Icon(
                          expenseIcon(e.kind),
                          color: accent,
                          size: 30,
                        ),
                        title: Text(
                          '${e.kind.label}   ·   ${_money(e.amount)}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          [
                            DateFormat('EEE d MMM yyyy').format(e.date),
                            if (e.note.isNotEmpty) e.note,
                          ].join('  ·  '),
                        ),
                        trailing: IconButton(
                          tooltip: 'Delete',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => log.deleteExpense(e),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

Future<void> showExpenseDialog(
  BuildContext context, {
  ExpenseKind kind = ExpenseKind.service,
}) async {
  final amount = TextEditingController();
  final note = TextEditingController();
  var k = kind;
  var date = DateTime.now();
  final e = await showDialog<Expense>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Add a cost'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final x in ExpenseKind.values)
                      ChoiceChip(
                        avatar: Icon(expenseIcon(x), size: 18),
                        label: Text(x.label),
                        selected: k == x,
                        onSelected: (_) => set(() => k = x),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(fontSize: 20),
                  decoration: const InputDecoration(
                    labelText: 'Amount',
                    suffixText: 'Rs',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: note,
                  style: const TextStyle(fontSize: 18),
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    hintText: 'e.g. Toyota Lanka, 85,000 km service',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  icon: const Icon(Icons.event_rounded),
                  label: Text(DateFormat('EEE d MMM yyyy').format(date)),
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: c,
                      initialDate: date,
                      firstDate: DateTime(date.year - 3),
                      lastDate: DateTime.now(),
                    );
                    if (d != null) set(() => date = d);
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final a = double.tryParse(amount.text.replaceAll(',', ''));
              if (a == null || a <= 0) return;
              Navigator.pop(
                c,
                Expense(date: date, kind: k, amount: a, note: note.text.trim()),
              );
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (e != null) TripLog.instance.addExpense(e);
}

// ---------------------------------------------------------------------------
// Parked car

class _ParkedTab extends StatelessWidget {
  const _ParkedTab();

  @override
  Widget build(BuildContext context) {
    final p = TripLog.instance.parked;
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final nav = AppSettings.instance.dockApp('nav');
    final pkg = nav == null || nav.startsWith('builtin:') ? null : nav;
    String ago(DateTime d) {
      final m = DateTime.now().difference(d).inMinutes;
      if (m < 1) return 'just now';
      if (m < 60) return '$m min ago';
      if (m < 60 * 24) return '${m ~/ 60} h ${m % 60} min ago';
      return DateFormat('EEE d MMM, h:mm a').format(d);
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: DashCard(
          padding: 28,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.local_parking_rounded, size: 72, color: accent),
              const SizedBox(height: 12),
              Text(
                p == null ? 'No parking spot yet' : 'Parked ${ago(p.time)}',
                style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                p == null
                    ? 'The spot is saved automatically each time you stop.'
                    : '${p.lat.toStringAsFixed(5)}, ${p.lng.toStringAsFixed(5)}',
                style: t.titleMedium?.copyWith(color: muted),
              ),
              const SizedBox(height: 22),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  if (p != null)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        padding: const EdgeInsets.all(18),
                      ),
                      icon: const Icon(Icons.map_rounded),
                      label: const Text(
                        'Open in Maps',
                        style: TextStyle(fontSize: 17),
                      ),
                      onPressed: () => More.showPlace(
                        p.lat,
                        p.lng,
                        label: 'Parked car',
                        package: pkg,
                      ),
                    ),
                  if (p != null)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.all(18),
                      ),
                      icon: const Icon(Icons.share_rounded),
                      label: const Text(
                        'Share',
                        style: TextStyle(fontSize: 17),
                      ),
                      onPressed: () => More.share(
                        'My car is parked here: https://maps.google.com/?q=${p.lat},${p.lng}',
                      ),
                    ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.all(18),
                    ),
                    icon: const Icon(Icons.my_location_rounded),
                    label: const Text(
                      'Save this spot now',
                      style: TextStyle(fontSize: 17),
                    ),
                    onPressed: () {
                      final ok = TripLog.instance.parkHere();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok ? 'Parking spot saved' : 'No GPS position yet',
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
