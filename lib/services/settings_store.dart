import 'package:shared_preferences/shared_preferences.dart';

/// The driver's saved settings, with the administrator's locked values laid
/// over them.
///
/// A locked value is only read, never saved: the driver's own choice stays
/// underneath and comes back as soon as the lock is gone.
class SettingsStore {
  SettingsStore(this.own);

  /// The driver's own values, without any locks.
  final SharedPreferences own;

  Map<String, Object> _locked = const {};

  /// Told when the driver tries to change a locked setting.
  void Function(String key)? onLockedWrite;

  bool isLocked(String key) => _locked.containsKey(key);

  void lock(Map<String, Object> values) => _locked = Map.unmodifiable(values);

  // A value of the wrong type can't come this far (see remote_catalog.dart),
  // but reading one must never stop the launcher from starting.
  T? _read<T>(String key, T? Function(String) saved) {
    final v = _locked[key];
    return v is T ? v : saved(key);
  }

  bool? getBool(String key) => _read(key, own.getBool);
  int? getInt(String key) => _read(key, own.getInt);
  double? getDouble(String key) => _read(key, own.getDouble);
  String? getString(String key) => _read(key, own.getString);
  List<String>? getStringList(String key) => _read(key, own.getStringList);
  bool containsKey(String key) => isLocked(key) || own.containsKey(key);

  Future<bool> _write(String key, Future<bool> Function() save) {
    if (!isLocked(key)) return save();
    onLockedWrite?.call(key);
    return Future.value(false);
  }

  Future<bool> setBool(String key, bool v) =>
      _write(key, () => own.setBool(key, v));
  Future<bool> setInt(String key, int v) =>
      _write(key, () => own.setInt(key, v));
  Future<bool> setDouble(String key, double v) =>
      _write(key, () => own.setDouble(key, v));
  Future<bool> setString(String key, String v) =>
      _write(key, () => own.setString(key, v));
  Future<bool> setStringList(String key, List<String> v) =>
      _write(key, () => own.setStringList(key, v));
  Future<bool> remove(String key) => _write(key, () => own.remove(key));
}
