import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps the routes of saved drives, and the names of the places they went
/// to. Separate from the settings on purpose: those are written to disk all
/// the time while driving (odometer), and routes would make that slow.
class RouteStore {
  RouteStore._();

  static const _prefix = 'route_', _namesKey = 'placeNames';

  static SharedPreferencesAsync? _prefs;

  /// Tests use this instead of the disk.
  @visibleForTesting
  static Map<String, String>? memory;

  static Future<String?> _get(String key) async {
    final m = memory;
    if (m != null) return m[key];
    return (_prefs ??= SharedPreferencesAsync()).getString(key);
  }

  static Future<void> _set(String key, String? value) async {
    final m = memory;
    if (m != null) {
      value == null ? m.remove(key) : m[key] = value;
      return;
    }
    final p = _prefs ??= SharedPreferencesAsync();
    await (value == null ? p.remove(key) : p.setString(key, value));
  }

  /// The route of the drive with this id, or null when none was recorded.
  static Future<String?> route(int id) async {
    try {
      return await _get('$_prefix$id');
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(int id, String route) async {
    try {
      await _set('$_prefix$id', route);
    } catch (_) {} // storage full: the drive itself is still saved
  }

  static Future<void> remove(Iterable<int> ids) async {
    try {
      for (final id in ids) {
        await _set('$_prefix$id', null);
      }
    } catch (_) {}
  }

  /// All routes by drive id, for a backup file.
  static Future<Map<String, String>> export(Iterable<int> ids) async => {
    for (final id in ids) '$id': ?await route(id),
  };

  /// Puts back the routes of a backup file.
  static Future<void> import(Object? routes) async {
    if (routes is! Map) return;
    for (final e in routes.entries) {
      final id = int.tryParse('${e.key}');
      if (id != null && e.value is String) await save(id, e.value as String);
    }
  }

  static Future<Map<String, String>> names() async {
    try {
      final raw = await _get(_namesKey);
      return raw == null
          ? {}
          : Map<String, String>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveNames(Map<String, String> names) async {
    try {
      await _set(_namesKey, jsonEncode(names));
    } catch (_) {}
  }
}
