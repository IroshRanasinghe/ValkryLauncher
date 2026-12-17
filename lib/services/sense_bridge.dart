import 'package:flutter/services.dart';

/// A USB device with a serial chip. [address] is its "vid:pid".
typedef UsbDevice = ({String address, String name, String chip});

/// Talks to SenseChannel.kt: USB devices, tyre sensors, headlight signal.
class Sense {
  Sense._();

  static const _ch = MethodChannel('car_launcher/sense');
  static const _tyres = EventChannel('car_launcher/tyres');

  static Future<T?> _call<T>(String m, [Map<String, Object?>? a]) async {
    try {
      return await _ch.invokeMethod<T>(m, a);
    } on MissingPluginException {
      return null; // tests / no native side
    }
  }

  // ---- USB ----
  static Future<List<UsbDevice>> usbDevices() async => [
    for (final m in await _call<List<dynamic>>('usbDevices') ?? const [])
      (
        address: (m as Map)['address'] as String,
        name: m['name'] as String,
        chip: m['chip'] as String,
      ),
  ];

  /// Shows Android's permission question again if it was refused.
  static Future<void> usbAskAgain() => _call<bool>('usbAskAgain');

  /// Lets "always allow" survive the car being off.
  static Future<void> usbRemember(bool on) =>
      _call<bool>('usbRemember', {'on': on});

  // ---- Tyre sensors ----
  static Future<bool> tyrePermission() async =>
      await _call<bool>('tyrePermission') ?? false;

  static Future<void> tyreStart(String source, String? device) =>
      _call<bool>('tyreStart', {'source': source, 'device': device});

  static Future<void> tyreStop() => _call<bool>('tyreStop');

  static Future<bool> tyreSend(List<int> bytes) async =>
      await _call<bool>('tyreSend', {'bytes': Uint8List.fromList(bytes)}) ??
      false;

  static Stream<Map<String, dynamic>> tyres() => _tyres
      .receiveBroadcastStream()
      .map((e) => Map<String, dynamic>.from(e as Map));

  // ---- Head unit signals ----
  static Future<Map<String, String>> signals() async =>
      (await _call<Map<dynamic, dynamic>>('signals'))?.cast<String, String>() ??
      {};

  static Future<String?> signal(String key) =>
      _call<String>('signal', {'key': key});
}
