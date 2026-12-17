import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/service_stats.dart';
import '../services/settings.dart';
import '../services/trip_log.dart';
import '../services/units.dart';
import '../widgets/dash_card.dart';
import 'settings_screen.dart';
import 'trips_screen.dart' show showExpenseDialog;

const _gap = 14.0;

/// How an item or a paper is doing.
enum _State { ok, soon, late }

Color _stateColor(BuildContext context, _State s) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (s) {
    _State.ok => dark ? const Color(0xFF2BB673) : const Color(0xFF16945A),
    _State.soon => dark ? const Color(0xFFFFB300) : const Color(0xFFD98A00),
    _State.late => alertRed,
  };
}

Color _muted(BuildContext context) =>
    Theme.of(context).colorScheme.onSurfaceVariant;

/// Settings → Service: what is left on each service item, with graphs of
/// the distance driven, the costs and the car papers.
class ServicePage extends StatefulWidget {
  const ServicePage({super.key});

  @override
  State<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends State<ServicePage> {
  late ServiceItem _item = _mostUrgent();
  int? _week, _month;

  ServiceItem _mostUrgent() {
    final s = AppSettings.instance;
    double left(ServiceItem i) => s.serviceLeftKm(i) ?? double.infinity;
    return serviceItems.reduce((a, b) => left(b) < left(a) ? b : a);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TripLog.instance,
    builder: (context, _) => LayoutBuilder(builder: _page),
  );

  Widget _page(BuildContext context, BoxConstraints box) {
    final s = AppSettings.instance;
    final log = TripLog.instance;
    final now = DateTime.now();
    final wide = box.maxWidth >= 820;
    final pace = kmPerDay(log.trips, now);
    // Fill what is left of the screen under the cards.
    final chartHeight = (MediaQuery.sizeOf(context).height - 350).clamp(
      240.0,
      400.0,
    );
    final charts = [
      _distance(log.trips, now),
      _costs(log.expenses, now),
      const _PapersCard(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.odometerKm == null)
          const _OdometerPrompt()
        else ...[
          _grid(wide ? 4 : 2, [
            for (final i in serviceItems)
              _LifeCard(
                item: i,
                due: dueDate(s.serviceLeftKm(i) ?? 0, pace, now),
                selected: i == _item,
                onTap: () => setState(() => _item = i),
              ),
          ]),
          const SizedBox(height: _gap),
          _ItemActions(item: _item),
        ],
        const SizedBox(height: _gap),
        _grid(wide ? 3 : 1, [
          for (final c in charts) SizedBox(height: chartHeight, child: c),
        ]),
      ],
    );
  }

  /// [children] in rows of [cols], all of a row equally tall.
  Widget _grid(int cols, List<Widget> children) => Column(
    children: [
      for (var r = 0; r < children.length; r += cols) ...[
        if (r > 0) const SizedBox(height: _gap),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var c = r; c < r + cols; c++) ...[
                if (c > r) const SizedBox(width: _gap),
                Expanded(child: children[c]),
              ],
            ],
          ),
        ),
      ],
    ],
  );

  Widget _distance(List<Trip> trips, DateTime now) {
    final weeks = weeklyKm(trips, now);
    final day = DateFormat('d MMM');
    final w = _week;
    return _ChartCard(
      title: 'Distance per week',
      value: Units.longDistance(
        w == null ? averageWeekKm(trips, now) : weeks[w].km,
      ),
      note: w == null
          ? 'weekly average'
          : 'week of ${day.format(weeks[w].start)}',
      empty: weeks.every((w) => w.km == 0)
          ? 'Fills in by itself as you drive.'
          : null,
      values: [for (final w in weeks) w.km],
      labels: [for (final w in weeks) day.format(w.start)],
      describe: Units.longDistance,
      minLabelWidth: 54,
      selected: w,
      onSelect: (i) => setState(() => _week = i == _week ? null : i),
    );
  }

  Widget _costs(List<Expense> expenses, DateTime now) {
    final months = monthlyServiceCosts(expenses, now.year);
    final m = _month;
    String money(num v) => 'Rs ${NumberFormat('#,##0').format(v)}';
    String name(int i, String f) => DateFormat(f).format(DateTime(2026, i + 1));
    return _ChartCard(
      title: 'Service, repair and tyre costs',
      value: money(m == null ? months.reduce((a, b) => a + b) : months[m]),
      note: 'in ${m == null ? now.year : name(m, 'MMMM')}',
      empty: months.every((v) => v == 0)
          ? 'No costs added in ${now.year}. Tap + to add one.'
          : null,
      values: months,
      labels: [for (var i = 0; i < 12; i++) name(i, 'MMM')],
      describe: money,
      minLabelWidth: 30,
      selected: m,
      onSelect: (i) => setState(() => _month = i == _month ? null : i),
      action: IconButton(
        tooltip: 'Add a cost',
        icon: const Icon(Icons.add_rounded),
        onPressed: () => showExpenseDialog(context),
      ),
    );
  }
}

/// The reading and its button, for the top of the Service screen.
class OdometerButton extends StatelessWidget {
  const OdometerButton({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppSettings.instance,
    builder: (context, _) {
      final odo = AppSettings.instance.odometerKm;
      if (odo == null) return const SizedBox();
      return Tooltip(
        message: 'Correct the odometer',
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            foregroundColor: Theme.of(context).colorScheme.onSurface,
          ),
          icon: const Icon(Icons.edit_rounded),
          label: Text(
            Units.longDistance(odo),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          onPressed: () => _editOdometer(context, odo),
        ),
      );
    },
  );
}

/// Shown instead of the cards until the odometer is known.
class _OdometerPrompt extends StatelessWidget {
  const _OdometerPrompt();

  @override
  Widget build(BuildContext context) => DashCard(
    child: Row(
      children: [
        Icon(Icons.speed_rounded, color: accent, size: 40),
        const SizedBox(width: 16),
        const Expanded(
          child: Text(
            'Enter what your dashboard shows once. The launcher then counts '
            'up with GPS and shows what is left on each service.',
            style: TextStyle(fontSize: 17),
          ),
        ),
        const SizedBox(width: 16),
        FilledButton.icon(
          icon: const Icon(Icons.edit_rounded),
          label: const Text('Enter odometer'),
          onPressed: () => _editOdometer(context, null),
        ),
      ],
    ),
  );
}

Future<void> _editOdometer(BuildContext context, double? current) async {
  final c = TextEditingController(
    text: current == null ? '' : Units.speedNumber(current),
  );
  final value = await showDialog<double>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Odometer reading'),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          style: const TextStyle(fontSize: 24),
          decoration: InputDecoration(suffixText: Units.distanceUnit),
          onSubmitted: (v) => Navigator.pop(context, double.tryParse(v)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            double.tryParse(c.text.replaceAll(',', '').trim()),
          ),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  if (value != null && value >= 0) {
    AppSettings.instance.setOdometer(Units.toKm(value));
  }
}

/// How much of something is left: a rounded bar, 0 to 1.
class _LifeBar extends StatelessWidget {
  const _LifeBar(this.value, this.state, {this.height = 10});

  final double value;
  final _State state;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: LinearProgressIndicator(
      value: value.clamp(0.0, 1.0),
      minHeight: height,
      borderRadius: BorderRadius.circular(height / 2),
      color: _stateColor(context, state),
      backgroundColor: _muted(context).withValues(alpha: 0.18),
    ),
  );
}

/// One service item: distance left, its bar and when it is due.
class _LifeCard extends StatelessWidget {
  const _LifeCard({
    required this.item,
    required this.due,
    required this.selected,
    required this.onTap,
  });

  final ServiceItem item;
  final DateTime? due;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final left = s.serviceLeftKm(item);
    final (state, status) = left == null
        ? (_State.ok, 'Tap Done today to start')
        : left < 0
        ? (_State.late, 'Overdue')
        : left <= 500
        ? (_State.soon, 'Due soon')
        : (_State.ok, 'Good');
    final d = due;
    final date = d == null
        ? ''
        : '  about ${DateFormat(d.year == DateTime.now().year ? 'd MMM' : 'd MMM yyyy').format(d)}';
    return Semantics(
      selected: selected,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(s.flatCards ? 20 : 24),
          border: selected ? Border.all(color: accent, width: 2) : null,
        ),
        child: DashCard(
          padding: 16,
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(item.icon, color: accent, size: 24),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: _BigValue(
                  left == null ? '–' : Units.longDistance(left.abs()),
                  left == null
                      ? ''
                      : left < 0
                      ? 'over'
                      : 'left',
                  size: 30,
                ),
              ),
              const SizedBox(height: 10),
              _LifeBar((left ?? 0) / s.serviceInterval(item), state),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (left != null) ...[
                    CircleAvatar(
                      radius: 5,
                      backgroundColor: _stateColor(context, state),
                    ),
                    const SizedBox(width: 7),
                  ],
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: status,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                        children: [
                          TextSpan(
                            text: date,
                            style: TextStyle(
                              fontWeight: FontWeight.w400,
                              color: _muted(context),
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15),
                    ),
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

/// A big number with a quiet word after it.
class _BigValue extends StatelessWidget {
  const _BigValue(this.value, this.note, {this.size = 26});

  final String value, note;
  final double size;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: value,
      style: TextStyle(fontSize: size, fontWeight: FontWeight.w700),
      children: [
        TextSpan(
          text: '  $note',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w400,
            color: _muted(context),
          ),
        ),
      ],
    ),
    maxLines: 1,
  );
}

/// Interval choices and "Done today" for the chosen item.
class _ItemActions extends StatelessWidget {
  const _ItemActions({required this.item});

  final ServiceItem item;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final every = s.serviceInterval(item);
    final done = s.serviceDoneAt(item);
    return DashCard(
      padding: 12,
      child: Row(
        children: [
          const SizedBox(width: 6),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${item.label} every',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                for (final km in Units.choices(item.choices, [
                  for (final km in item.choices)
                    (km / Units.kmPerMile / 500).round() * 500,
                ], every))
                  ChoiceChip(
                    showCheckmark: false,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 9,
                    ),
                    shape: const StadiumBorder(),
                    selectedColor: accent.withValues(alpha: 0.25),
                    labelStyle: TextStyle(
                      fontSize: 15,
                      fontWeight: km == every
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    label: Text(Units.longDistance(km)),
                    selected: km == every,
                    onSelected: (_) => s.setServiceInterval(item, km),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (done != null) ...[
                Text('Last done at', style: TextStyle(color: _muted(context))),
                Text(
                  Units.longDistance(done),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: accent.computeLuminance() > 0.3
                  ? Colors.black
                  : Colors.white,
              minimumSize: const Size(0, 48),
            ),
            icon: const Icon(Icons.check_rounded),
            label: const Text('Done today'),
            onPressed: () => s.markServiced(item),
          ),
        ],
      ),
    );
  }
}

/// A card with one number and a column graph; tapping a column shows its
/// own number, tapping it again goes back to the total.
class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.value,
    required this.note,
    required this.values,
    required this.labels,
    required this.describe,
    required this.minLabelWidth,
    required this.selected,
    required this.onSelect,
    this.empty,
    this.action,
  });

  final String title, value, note;

  /// Said instead of the graph when there is nothing to draw.
  final String? empty;
  final List<double> values;
  final List<String> labels;
  final String Function(num) describe;

  /// With less room than this a column, every second label is left out.
  final double minLabelWidth;
  final int? selected;
  final ValueChanged<int> onSelect;
  final Widget? action;

  @override
  Widget build(BuildContext context) => DashCard(
    padding: 16,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 32,
          child: Row(
            children: [
              Expanded(child: _ChartTitle(title)),
              ?action,
            ],
          ),
        ),
        if (empty case final text?)
          Expanded(
            child: Center(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: _muted(context)),
              ),
            ),
          )
        else ...[
          FittedBox(fit: BoxFit.scaleDown, child: _BigValue(value, note)),
          const SizedBox(height: 10),
          Expanded(child: LayoutBuilder(builder: _bars)),
        ],
      ],
    ),
  );

  Widget _bars(BuildContext context, BoxConstraints box) {
    final top = values.reduce((a, b) => a > b ? a : b);
    final slot = box.maxWidth / values.length;
    final step = slot < minLabelWidth ? 2 : 1;
    final muted = _muted(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Semantics(
              button: true,
              selected: i == selected,
              label: '${labels[i]}: ${describe(values[i])}',
              excludeSemantics: true,
              onTap: () => onSelect(i),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelect(i),
                child: Column(
                  children: [
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: muted.withValues(alpha: 0.3),
                            ),
                          ),
                        ),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            heightFactor: top <= 0 ? 0 : values[i] / top,
                            child: Container(
                              width: (slot * 0.65).clamp(6.0, 22.0),
                              decoration: BoxDecoration(
                                color: accent.withValues(
                                  alpha: selected == null || i == selected
                                      ? 1
                                      : 0.4,
                                ),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 24,
                      child: i % step != 0
                          ? null
                          : OverflowBox(
                              maxWidth: slot * step,
                              child: Text(
                                labels[i],
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(fontSize: 13, color: muted),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ChartTitle extends StatelessWidget {
  const _ChartTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontSize: 15, color: _muted(context)),
  );
}

/// Days left on each paper, on a scale of 12 months. Tap to change them.
class _PapersCard extends StatelessWidget {
  const _PapersCard();

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return DashCard(
      padding: 16,
      onTap: () => _editPapers(context),
      child: Column(
        children: [
          SizedBox(
            height: 32,
            child: Row(
              children: [
                const Expanded(
                  child: _ChartTitle('Car papers, next 12 months'),
                ),
                Icon(Icons.chevron_right_rounded, color: _muted(context)),
              ],
            ),
          ),
          for (final p in papers)
            Expanded(child: _row(context, p, s.paperDaysLeft(p))),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, Paper p, int? left) {
    final s = AppSettings.instance;
    final state = left == null || left > s.paperWarnDays
        ? _State.ok
        : left <= 0
        ? _State.late
        : _State.soon;
    final text = switch (left) {
      null => 'Set date',
      < 0 => 'Expired',
      0 => 'Today',
      1 => '1 day',
      > 365 => DateFormat('d MMM yyyy').format(s.paperDate(p)!),
      _ => '$left days',
    };
    return Row(
      children: [
        Icon(p.icon, color: accent, size: 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      p.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                  Text(
                    text,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: left == null ? _muted(context) : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              _LifeBar((left ?? 0) / 365, state, height: 8),
            ],
          ),
        ),
      ],
    );
  }
}

/// The dates of the car papers and when to be reminded.
Future<void> _editPapers(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Car papers'),
    content: SizedBox(
      width: 640,
      child: ListenableBuilder(
        listenable: AppSettings.instance,
        builder: (context, _) {
          final s = AppSettings.instance;
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SettingsRow(
                  title: 'Remind me',
                  subtitle:
                      'A reminder appears on the home screen this long before',
                  child: SettingsPills<int>(
                    values: const [7, 14, 30, 60],
                    selected: s.paperWarnDays,
                    label: (d) => d == 7 ? '1 week' : '$d days',
                    onSelect: (d) => s.paperWarnDays = d,
                  ),
                ),
                const Divider(),
                for (final p in papers)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: _PaperRow(paper: p),
                  ),
              ],
            ),
          );
        },
      ),
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  ),
);

class _PaperRow extends StatelessWidget {
  const _PaperRow({required this.paper});

  final Paper paper;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final t = Theme.of(context).textTheme;
    final date = s.paperDate(paper);
    final left = s.paperDaysLeft(paper);
    final (color, status) = switch (left) {
      null => (
        Theme.of(context).colorScheme.onSurfaceVariant,
        'Expiry date not set',
      ),
      < 0 => (alertRed, 'Expired ${DateFormat('d MMM yyyy').format(date!)}'),
      0 => (alertRed, 'Expires today'),
      final d when d <= s.paperWarnDays => (
        Colors.orange,
        'Expires in $d day${d == 1 ? '' : 's'} (${DateFormat('d MMM').format(date!)})',
      ),
      _ => (
        Theme.of(context).colorScheme.onSurfaceVariant,
        'Valid until ${DateFormat('d MMM yyyy').format(date!)}',
      ),
    };
    return Row(
      children: [
        Icon(paper.icon, color: accent, size: 30),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                paper.label,
                style: t.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                status,
                style: t.bodyLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        if (date != null)
          IconButton(
            tooltip: 'Clear',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => s.setPaperDate(paper, null),
          ),
        OutlinedButton.icon(
          icon: const Icon(Icons.event_rounded),
          label: Text(date == null ? 'Set date' : 'Renewed'),
          onPressed: () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              helpText: '${paper.label}: valid until',
              initialDate: date ?? DateTime(now.year + 1, now.month, now.day),
              firstDate: DateTime(now.year - 2),
              lastDate: DateTime(now.year + 15),
            );
            if (picked != null) s.setPaperDate(paper, picked);
          },
        ),
      ],
    );
  }
}
