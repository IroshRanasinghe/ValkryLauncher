/// Reading what tyre-pressure sensors send. No state, no Flutter.
library;

import 'dart:typed_data';

class TyreReading {
  const TyreReading({
    required this.kpa,
    this.tempC,
    this.batteryLow = false,
    this.alarm = false,
    required this.at,
  });

  /// Pressure above the air outside, as on a tyre gauge.
  final double kpa;
  final double? tempC;
  final bool batteryLow;

  /// The sensor itself is warning (on most: it is losing air).
  final bool alarm;
  final DateTime at;

  Map<String, Object?> toJson() => {
    'kpa': kpa,
    'c': tempC,
    'b': batteryLow,
    'at': at.millisecondsSinceEpoch,
  };

  static TyreReading? fromJson(Object? j) {
    if (j is! Map || j['kpa'] is! num || j['at'] is! int) return null;
    return TyreReading(
      kpa: (j['kpa'] as num).toDouble(),
      tempC: (j['c'] as num?)?.toDouble(),
      batteryLow: j['b'] == true,
      at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
    );
  }
}

/// Normal air pressure at sea level, for sensors that include it.
const _atmosphereKpa = 101.3;
const _kpaPerPsi = 6.894757;

bool _plausible(double kpa, double? c) =>
    kpa >= 0 && kpa < 1200 && (c == null || (c > -50 && c < 150));

/// A Bluetooth cap sensor's broadcast, or null when it isn't one we know.
///
/// [company] and [data] are the advert's manufacturer data, [services] its
/// 16-bit service numbers as hex.
TyreReading? readBleTyre({
  required int company,
  required List<int> data,
  required Iterable<String> services,
  required DateTime at,
}) {
  final uuids = {for (final s in services) s.toLowerCase()};
  // "BR" sensors: no real company number, the two bytes are status and battery.
  if (uuids.contains('27a5')) {
    if (data.length < 3) return null;
    final status = company & 0xFF, volts = (company >> 8) / 10;
    final temp = data[0].toSigned(8).toDouble();
    final absolute = (data[1] << 8 | data[2]) / 10 * _kpaPerPsi;
    final kpa = (absolute - _atmosphereKpa).clamp(0.0, double.infinity);
    if (!_plausible(kpa, temp)) return null;
    return TyreReading(
      kpa: kpa,
      tempC: temp,
      batteryLow: volts > 0 && volts < 2.5,
      alarm: status & 0x08 != 0,
      at: at,
    );
  }
  // "TPMS1_..." sensors: number and address (6), pressure in Pa (4),
  // temperature in 0.01 °C (4), battery %, alarm.
  const known = {
    'fbb0',
    'abb0',
    'aab0',
    'adb0',
    'dfb0',
    'acb0',
    'aeb0',
    'fa00',
  };
  if (data.length == 16 &&
      (uuids.any(known.contains) || (uuids.isEmpty && company == 0x0100))) {
    final b = ByteData.sublistView(Uint8List.fromList(data));
    final kpa = b.getInt32(6, Endian.little) / 1000;
    final temp = b.getInt32(10, Endian.little) / 100;
    if (data[14] > 100 || !_plausible(kpa, temp)) return null;
    return TyreReading(
      kpa: kpa,
      tempC: temp,
      batteryLow: data[14] < 15,
      alarm: data[15] != 0,
      at: at,
    );
  }
  return null;
}

/// Something a USB receiver sent.
sealed class UsbTyreEvent {
  const UsbTyreEvent(this.position);

  /// The receiver's own number for the wheel: 0x00, 0x01, 0x10, 0x11.
  final int position;
}

class UsbTyreData extends UsbTyreEvent {
  const UsbTyreData(super.position, this.reading);

  /// Null while the receiver hasn't heard from this sensor.
  final TyreReading? reading;
}

class UsbTyreLearnt extends UsbTyreEvent {
  const UsbTyreLearnt(super.position);
}

/// The frames of a USB receiver: 55 AA, length, body, all bytes XORed.
class UsbTyreDecoder {
  final _buffer = <int>[];

  static const positions = [0x00, 0x01, 0x10, 0x11];

  static List<int> frame(List<int> body) {
    final f = [0x55, 0xAA, body.length + 4, ...body];
    return [...f, f.reduce((a, b) => a ^ b)];
  }

  static List<int> learn(int position) => frame([0x01, position]);
  static List<int> stopLearning() => frame([0x06, 0x00]);

  List<UsbTyreEvent> add(List<int> bytes, DateTime at) {
    _buffer.addAll(bytes);
    final out = <UsbTyreEvent>[];
    while (_buffer.length >= 4) {
      final length = _buffer[2];
      if (_buffer[0] != 0x55 ||
          _buffer[1] != 0xAA ||
          length < 5 ||
          length > 32) {
        _buffer.removeAt(0);
        continue;
      }
      if (_buffer.length < length) break; // the rest is still coming
      final f = _buffer.sublist(0, length);
      if (f.reduce((a, b) => a ^ b) != 0) {
        _buffer.removeAt(0);
        continue;
      }
      _buffer.removeRange(0, length);
      if (_event(f, at) case final e?) out.add(e);
    }
    return out;
  }

  UsbTyreEvent? _event(List<int> f, DateTime at) {
    if (f[2] == 6 && (f[3] == 0x18 || f[3] == 0x02)) {
      return positions.contains(f[4]) ? UsbTyreLearnt(f[4]) : null;
    }
    if (f[2] != 8 || !positions.contains(f[3])) return null;
    final status = f[6];
    // 0x20 / 0x80: the receiver lost this sensor. All zero: never heard it.
    if (status & 0xA0 != 0 || (f[4] == 0 && f[5] == 0)) {
      return UsbTyreData(f[3], null);
    }
    return UsbTyreData(
      f[3],
      TyreReading(
        kpa: f[4] * 3.44,
        tempC: f[5] - 50.0,
        batteryLow: status & 0x10 != 0,
        alarm: status & 0x08 != 0,
        at: at,
      ),
    );
  }
}
