import 'extra_bridge.dart';
import 'settings.dart';
import 'weather_service.dart';

/// Bright screen by day, dimmer after sunset (sunrise / sunset come from
/// the weather service for the car's location).
class AutoBrightness {
  AutoBrightness._();

  static String? _last;

  static void start() {
    AppSettings.instance.addListener(_sync);
    WeatherService.instance.addListener(_sync);
    _sync();
  }

  static Future<void> _sync() async {
    final s = AppSettings.instance;
    if (!s.autoBrightness) {
      _last = null;
      return;
    }
    final night = WeatherService.instance.isNight;
    final pct = night ? s.nightBrightness : s.dayBrightness;
    final key = '$night|$pct';
    if (key == _last) return;
    if (await Extra.setBrightness((pct * 255 / 100).round())) _last = key;
  }
}
