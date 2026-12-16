import 'dart:math';

import 'package:flutter/material.dart';

import '../services/car_link.dart';
import '../services/settings.dart';
import '../services/units.dart';
import '../widgets/dash_card.dart';
import 'settings_screen.dart';

const _green = Color(0xFF2ECC71);
const _blue = Color(0xFF2F9BFF);
const _orange = Color(0xFFFF8A1A);

/// Hybrid battery charge, an energy-flow picture (engine, battery,
/// wheels) and how much of the trip was driven on electricity.
class HybridScreen extends StatefulWidget {
  const HybridScreen({super.key});

  @override
  State<HybridScreen> createState() => _HybridScreenState();
}

class _HybridScreenState extends State<HybridScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void initState() {
    super.initState();
    CarLink.instance.simulateDrive(true);
  }

  @override
  void dispose() {
    CarLink.instance.simulateDrive(false);
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final link = CarLink.instance;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    'Hybrid',
                    style: t.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    icon: const Icon(Icons.tune_rounded),
                    label: const Text('Battery reading'),
                    onPressed: () => showHybridSetup(context),
                  ),
                  const SizedBox(width: 10),
                  IconButton.filledTonal(
                    iconSize: 30,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: ListenableBuilder(
                  listenable: link,
                  builder: (context, _) {
                    if (link.state != LinkState.connected) {
                      return _Message(
                        'Connect an OBD adapter to see the hybrid battery.',
                        button: (
                          'Set up car data',
                          () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const SettingsScreen(
                                section: SettingsSection.link,
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                    final flow = link.energyFlow;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 4,
                          child: DashCard(
                            child: Column(
                              children: [
                                const CardLabel('Hybrid battery'),
                                Expanded(child: _SocGauge(soc: link.soc)),
                                if (link.soc == null)
                                  Text(
                                    'Not reported by this car / adapter.\nTry "Battery reading" above.',
                                    textAlign: TextAlign.center,
                                    style: t.bodyMedium,
                                  )
                                else
                                  SizedBox(
                                    height: 46,
                                    child: _Spark(values: link.socHistory),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 6,
                          child: DashCard(
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    const CardLabel('Energy flow'),
                                    const Spacer(),
                                    Text(
                                      flow.label,
                                      style: t.titleLarge?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        color: accent,
                                      ),
                                    ),
                                  ],
                                ),
                                Expanded(
                                  child: AnimatedBuilder(
                                    animation: _flow,
                                    builder: (context, _) => CustomPaint(
                                      size: Size.infinite,
                                      painter: _FlowPainter(
                                        flow: flow,
                                        t: _flow.value,
                                        soc: link.soc,
                                        dark:
                                            Theme.of(context).brightness ==
                                            Brightness.dark,
                                      ),
                                    ),
                                  ),
                                ),
                                Text(flow.detail, style: t.titleMedium),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 3,
                          child: DashCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _stat(
                                  t,
                                  'On battery this trip',
                                  link.evShare == null
                                      ? '—'
                                      : '${(link.evShare! * 100).round()}%',
                                ),
                                _stat(
                                  t,
                                  'EV distance',
                                  Units.distance(link.evKm),
                                ),
                                _stat(
                                  t,
                                  'Engine',
                                  link.rpm == null
                                      ? '—'
                                      : link.rpm == 0
                                      ? 'Off'
                                      : '${link.rpm!.round()} rpm',
                                ),
                                _stat(
                                  t,
                                  'Fuel economy',
                                  link.tripKmL == null
                                      ? '—'
                                      : Units.economy(link.tripKmL!),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(TextTheme t, String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: t.bodyLarge),
      Text(
        value,
        style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
      ),
    ],
  );
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.button});

  final String text;
  final (String, VoidCallback)? button;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.electric_car_rounded, size: 72, color: accent),
        const SizedBox(height: 12),
        Text(text, style: Theme.of(context).textTheme.titleLarge),
        if (button != null) ...[
          const SizedBox(height: 16),
          FilledButton(onPressed: button!.$2, child: Text(button!.$1)),
        ],
      ],
    ),
  );
}

/// Ring with eight battery bars, like the car's own display.
class _SocGauge extends StatelessWidget {
  const _SocGauge({required this.soc});

  final double? soc;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return CustomPaint(
      painter: _SocPainter(
        soc: soc,
        dark: Theme.of(context).brightness == Brightness.dark,
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              soc == null ? '—' : '${soc!.round()}%',
              style: t.displayMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text('charge', style: t.titleMedium),
          ],
        ),
      ),
    );
  }
}

class _SocPainter extends CustomPainter {
  _SocPainter({required this.soc, required this.dark});

  final double? soc;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = min(size.width, size.height) / 2 - 10;
    const bars = 8;
    const gap = 0.07;
    const start = 0.75 * pi, sweep = 1.5 * pi;
    final lit = soc == null ? 0 : (soc! / 100 * bars).ceil().clamp(0, bars);
    for (var i = 0; i < bars; i++) {
      final a = start + sweep * i / bars + gap / 2;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.16
        ..strokeCap = StrokeCap.butt
        ..color = i < lit
            ? Color.lerp(_orange, _green, i / (bars - 1))!
            : (dark ? Colors.white : Colors.black).withValues(alpha: 0.1);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        a,
        sweep / bars - gap,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SocPainter old) => old.soc != soc || old.dark != dark;
}

class _Spark extends StatelessWidget {
  const _Spark({required this.values});

  final List<double> values;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.infinite, painter: _SparkPainter(values));
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.values) : _sig = values.length + (values.lastOrNull ?? 0);

  final List<double> values;
  final double _sig;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final lo = values.reduce(min) - 1, hi = values.reduce(max) + 1;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height * (1 - (values[i] - lo) / (hi - lo));
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..color = _green,
    );
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old._sig != _sig;
}

/// Engine (top left), battery (bottom left) and wheels (right), with moving
/// dots along whichever paths carry energy.
class _FlowPainter extends CustomPainter {
  _FlowPainter({
    required this.flow,
    required this.t,
    required this.soc,
    required this.dark,
  });

  final EnergyFlow flow;
  final double t;
  final double? soc;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final engine = Offset(w * 0.18, h * 0.26);
    final battery = Offset(w * 0.18, h * 0.76);
    final wheels = Offset(w * 0.8, h * 0.5);
    final hub = Offset(w * 0.5, h * 0.5);
    final idle = (dark ? Colors.white : Colors.black).withValues(alpha: 0.12);

    void line(Offset a, Offset b) => canvas.drawLine(
      a,
      b,
      Paint()
        ..color = idle
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round,
    );
    line(engine, hub);
    line(battery, hub);
    line(hub, wheels);

    void stream(Offset a, Offset b, Color color) {
      canvas.drawLine(
        a,
        b,
        Paint()
          ..color = color.withValues(alpha: 0.35)
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round,
      );
      final dot = Paint()..color = color;
      for (var k = 0; k < 3; k++) {
        final f = (t + k / 3) % 1;
        canvas.drawCircle(Offset.lerp(a, b, f)!, 7, dot);
      }
    }

    switch (flow) {
      case EnergyFlow.stopped:
        break;
      case EnergyFlow.ev:
        stream(battery, hub, _blue);
        stream(hub, wheels, _blue);
      case EnergyFlow.engine:
        stream(engine, hub, _orange);
        stream(hub, wheels, _orange);
      case EnergyFlow.boost:
        stream(engine, hub, _orange);
        stream(battery, hub, _blue);
        stream(hub, wheels, _orange);
      case EnergyFlow.charging:
        stream(engine, hub, _orange);
        stream(hub, battery, _green);
      case EnergyFlow.regen:
        stream(wheels, hub, _green);
        stream(hub, battery, _green);
    }

    void node(Offset c, IconData icon, String label, bool on, Color color) {
      final r = min(w, h) * 0.13;
      canvas.drawCircle(
        c,
        r,
        Paint()..color = dark ? const Color(0xFF1B2230) : Colors.white,
      );
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = on ? color : idle,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: r * 0.95,
            color: on ? color : (dark ? Colors.white54 : Colors.black45),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
      final lp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontFamily: 'Roboto',
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: dark ? Colors.white70 : Colors.black87,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      lp.paint(canvas, c + Offset(-lp.width / 2, r + 6));
    }

    final engineOn =
        flow == EnergyFlow.engine ||
        flow == EnergyFlow.boost ||
        flow == EnergyFlow.charging;
    final batteryOn = flow != EnergyFlow.stopped && flow != EnergyFlow.engine;
    final wheelsOn = flow != EnergyFlow.stopped && flow != EnergyFlow.charging;
    node(engine, Icons.local_gas_station_rounded, 'Engine', engineOn, _orange);
    node(
      battery,
      Icons.battery_charging_full_rounded,
      soc == null ? 'Battery' : 'Battery ${soc!.round()}%',
      batteryOn,
      flow == EnergyFlow.charging || flow == EnergyFlow.regen ? _green : _blue,
    );
    node(
      wheels,
      Icons.directions_car_filled_rounded,
      'Wheels',
      wheelsOn,
      flow == EnergyFlow.regen
          ? _green
          : (flow == EnergyFlow.ev ? _blue : _orange),
    );
  }

  @override
  bool shouldRepaint(_FlowPainter old) =>
      old.t != t || old.flow != flow || old.soc != soc || old.dark != dark;
}

/// Lets the driver use a car-specific command when the standard one gives
/// nothing (Toyota hybrids usually need the hybrid ECU's own request).
Future<void> showHybridSetup(BuildContext context) async {
  final s = AppSettings.instance;
  final query = TextEditingController(text: s.hybridQuery);
  var byte = s.hybridByte;
  var scale = s.hybridScale;
  await showDialog<void>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Hybrid battery reading'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Leave the command empty to use the standard reading (PID 015B). '
                  'If your car shows nothing, enter the commands your OBD app uses '
                  'for the hybrid battery, separated by ";" (for example a header '
                  'command followed by the request). The normal header is restored '
                  'after each reading.',
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: query,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 18),
                  decoration: const InputDecoration(
                    labelText: 'Commands',
                    hintText: 'empty = standard 015B',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Charge is in data byte'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (var i = 0; i < 8; i++)
                      ChoiceChip(
                        label: Text(String.fromCharCode(65 + i)),
                        selected: byte == i,
                        onSelected: (_) => set(() => byte = i),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('Turn the byte into percent'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (var i = 0; i < hybridScales.length; i++)
                      ChoiceChip(
                        label: Text(hybridScales[i].$1),
                        selected: scale == i,
                        onSelected: (_) => set(() => scale = i),
                      ),
                  ],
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
              s.hybridByte = byte;
              s.hybridScale = scale;
              s.hybridQuery = query.text;
              Navigator.pop(c);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}
