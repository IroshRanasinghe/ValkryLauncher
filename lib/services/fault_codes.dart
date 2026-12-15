/// Engine fault codes (OBD-II mode 03 / 07) and plain-language meanings
/// for the common ones, including Toyota hybrid codes seen on the Aqua.
library;

/// Decodes a mode 03 / 07 reply into codes such as "P0420".
///
/// [raw] is the ELM327 reply with spaces removed; [can] is true for CAN
/// protocols (ISO 15765), where a count byte follows the mode byte.
List<String> decodeFaultCodes(
  String raw, {
  required bool can,
  int mode = 0x43,
}) {
  final codes = <String>{};
  final lines = raw
      .split('\n')
      .map((l) => l.trim().replaceFirst(RegExp(r'^[0-9A-Fa-f]:'), ''))
      .where((l) => RegExp(r'^[0-9A-Fa-f]+$').hasMatch(l))
      .toList();
  final modeHex = mode.toRadixString(16).toUpperCase();

  void readPairs(String hex) {
    for (var i = 0; i + 4 <= hex.length; i += 4) {
      final c = _code(hex.substring(i, i + 4));
      if (c != null) codes.add(c);
    }
  }

  if (can) {
    // Single or multi frame: join everything after the length line, then
    // read "43 NN code code ..." (several ECUs may answer in turn).
    final joined = lines.where((l) => l.length > 3).join().toUpperCase();
    int find(int from) {
      var i = joined.indexOf(modeHex, from);
      while (i >= 0 && i.isOdd) {
        i = joined.indexOf(modeHex, i + 1);
      }
      return i;
    }

    var i = find(0);
    while (i >= 0 && i + 4 <= joined.length) {
      final count =
          int.tryParse(joined.substring(i + 2, i + 4), radix: 16) ?? 0;
      final start = i + 4;
      final end = (start + count * 4).clamp(start, joined.length);
      readPairs(joined.substring(start, end));
      i = find(end);
    }
  } else {
    for (final l in lines) {
      final u = l.toUpperCase();
      if (u.startsWith(modeHex)) readPairs(u.substring(2));
    }
  }
  return codes.toList()..sort();
}

String? _code(String four) {
  if (four == '0000') return null;
  final v = int.tryParse(four, radix: 16);
  if (v == null) return null;
  const letters = ['P', 'C', 'B', 'U'];
  final letter = letters[v >> 14];
  final d1 = (v >> 12) & 0x3;
  final rest = (v & 0xFFF).toRadixString(16).toUpperCase().padLeft(3, '0');
  return '$letter$d1$rest';
}

/// Plain-language meaning, or a generic hint for unknown codes.
String describeFaultCode(String code) {
  final known = _meanings[code];
  if (known != null) return known;
  return switch (code[0]) {
    'P' =>
      code.startsWith('P0A') || code.startsWith('P3')
          ? 'Hybrid system fault'
          : 'Engine or transmission fault',
    'C' => 'Chassis fault (brakes, ABS, steering)',
    'B' => 'Body fault (airbags, lights, doors)',
    _ => 'Network or module fault',
  };
}

const _meanings = <String, String>{
  'P0010': 'Camshaft timing actuator circuit',
  'P0011': 'Camshaft timing too far advanced',
  'P0016': 'Crankshaft / camshaft position mismatch',
  'P0100': 'Air flow (MAF) sensor circuit',
  'P0101': 'Air flow (MAF) sensor reading out of range',
  'P0110': 'Intake air temperature sensor circuit',
  'P0115': 'Coolant temperature sensor circuit',
  'P0116': 'Coolant temperature sensor reading out of range',
  'P0125': 'Engine takes too long to warm up',
  'P0128': 'Thermostat stuck open (engine runs cold)',
  'P0130': 'Oxygen sensor circuit (bank 1, sensor 1)',
  'P0136': 'Oxygen sensor circuit (bank 1, sensor 2)',
  'P0171': 'Engine running lean (too much air)',
  'P0172': 'Engine running rich (too much fuel)',
  'P0300': 'Random misfire',
  'P0301': 'Misfire in cylinder 1',
  'P0302': 'Misfire in cylinder 2',
  'P0303': 'Misfire in cylinder 3',
  'P0304': 'Misfire in cylinder 4',
  'P0335': 'Crankshaft position sensor circuit',
  'P0340': 'Camshaft position sensor circuit',
  'P0401': 'EGR flow too low',
  'P0420': 'Catalytic converter efficiency low',
  'P0440': 'Fuel vapour (EVAP) system fault',
  'P0441': 'Fuel vapour (EVAP) purge flow incorrect',
  'P0442': 'Small fuel vapour leak (check the fuel cap)',
  'P0455': 'Large fuel vapour leak (check the fuel cap)',
  'P0456': 'Very small fuel vapour leak',
  'P0500': 'Vehicle speed sensor',
  'P0505': 'Idle control system',
  'P0560': '12 V system voltage',
  'P0562': '12 V system voltage low',
  'P0606': 'Engine computer internal fault',
  'P0700': 'Transmission fault (more codes in the transmission computer)',
  'P0A0F': 'Engine failed to start (hybrid)',
  'P0A1A': 'Hybrid motor control module',
  'P0A3F': 'Motor position sensor (MG2)',
  'P0A7F': 'Hybrid battery pack worn out',
  'P0A80': 'Replace hybrid battery pack',
  'P0A93': 'Inverter cooling system (check the inverter pump)',
  'P0A94': 'DC/DC converter performance',
  'P0AA6': 'Hybrid battery voltage isolation fault',
  'P0ADB': 'Hybrid battery fan circuit',
  'P3000': 'Hybrid battery control system',
  'P3004': 'Power cable malfunction',
  'P3190': 'Poor engine power (hybrid)',
  'P3191': 'Engine does not start (hybrid)',
  'P3193': 'Fuel run out',
  'C1201': 'Engine control system fault reported to brakes',
  'C1241': 'Low battery voltage reported by the brake system',
  'C1259': 'Hybrid regenerative brake system',
  'U0100': 'Lost communication with the engine computer',
  'U0293': 'Lost communication with the hybrid computer',
};
