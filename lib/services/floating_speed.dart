import 'drive_tracker.dart';
import 'extra_bridge.dart';
import 'speed_limits.dart';
import 'settings.dart';

/// Keeps the floating speed bubble in step with the settings.
class FloatingSpeed {
  FloatingSpeed._();

  static String? _last;

  static void start() {
    AppSettings.instance.addListener(_sync);
    SpeedLimits.instance.addListener(_sync);
    _sync();
  }

  static Future<void> _sync() async {
    final s = AppSettings.instance;
    final key = s.floatingSpeed
        ? '${DriveTracker.instance.activeLimit}|${s.accentColor.toARGB32()}|${s.floatingSize}|${s.miles}|${s.meterAt50}'
        : 'off';
    if (key == _last) return;
    _last = key;
    if (!s.floatingSpeed) {
      await Extra.overlayStop();
      return;
    }
    final ok = await Extra.overlayStart(
      limit: DriveTracker.instance.activeLimit,
      color: s.accentColor.toARGB32(),
      size: s.floatingSize,
      miles: s.miles,
      factor: s.meterFactor,
    );
    if (!ok) _last = null; // permission missing; try again later
  }

  /// Call when returning to the app (permission may have been granted).
  static void retry() {
    _last = null;
    _sync();
  }
}
