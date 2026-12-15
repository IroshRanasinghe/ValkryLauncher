import 'drive_tracker.dart';
import 'extra_bridge.dart';
import 'settings.dart';

/// Raises the music volume as the car goes faster (road and wind noise),
/// and brings it back down when slowing. If the driver changes the volume
/// by hand, that becomes the new base level.
class SpeedVolume {
  SpeedVolume._();

  static final instance = SpeedVolume._();

  int? _base; // volume the driver chose at low speed
  int? _lastSet; // what we set last, to spot manual changes
  int _boost = 0;
  bool _busy = false;

  void start() => DriveTracker.instance.addListener(_update);

  /// Extra volume steps for a speed: one step per band above 40 km/h.
  static int boostFor(double kmh, int level) {
    if (level <= 0 || kmh < 40) return 0;
    final step = switch (level) {
      1 => 35.0,
      2 => 25.0,
      _ => 18.0,
    };
    return (1 + (kmh - 40) ~/ step).clamp(0, level + 2);
  }

  Future<void> _update() async {
    final level = AppSettings.instance.speedVolume;
    if (_busy) return;
    if (level == 0) {
      if (_boost != 0 && _base != null) {
        _busy = true;
        await Extra.setVolume(_base!);
        _busy = false;
      }
      _boost = 0;
      _base = null;
      _lastSet = null;
      return;
    }
    final want = boostFor(DriveTracker.instance.speedKmh, level);
    if (want == _boost && _base != null) return;
    _busy = true;
    try {
      final (now, max) = await Extra.volume();
      if (_base == null || (_lastSet != null && now != _lastSet)) {
        _base = now - _boost; // first run, or the driver changed it
      }
      _boost = want;
      final target = (_base! + _boost).clamp(0, max);
      if (target != now) await Extra.setVolume(target);
      _lastSet = target;
    } finally {
      _busy = false;
    }
  }
}
