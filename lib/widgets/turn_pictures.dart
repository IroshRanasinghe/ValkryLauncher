import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'car_view.dart';

/// The small pictures of a car, one for every degree, shown while it is being
/// turned.
///
/// First every [_coarse]th one is loaded all the way round, so that any angle
/// has something close; then each degree near the car's angle. Those far from
/// it are given back, so only about a third are in memory at once.
class TurnPictures extends ChangeNotifier {
  TurnPictures(this.paint, double angle) : _angle = angle {
    for (var i = 0; i < _loaders; i++) {
      _load();
    }
  }

  final CarPaint paint;

  static const _coarse = 4;

  /// Degrees each way from the car's angle that have every picture.
  static const _near = 24;

  /// Pictures loading at the same time.
  static const _loaders = 3;

  final _images = <int, ui.Image>{};
  final _busy = <int>{};
  int _running = 0;
  bool _disposed = false;

  double _angle;

  /// The way the car turns, 1 or -1: pictures ahead are loaded first.
  int _way = 1;

  @visibleForTesting
  Iterable<int> get loaded => _images.keys;

  /// Tells where the car is now.
  set angle(double v) {
    if (v == _angle) return;
    _way = v > _angle ? 1 : -1;
    _angle = v;
    _images.removeWhere((a, image) {
      final far = a % _coarse != 0 && _away(a, v) > _near * 1.5;
      if (far) image.dispose();
      return far;
    });
    while (_running < _loaders && _next() != null) {
      _load();
    }
  }

  static double _away(num a, num b) {
    final d = (a - b).abs() % 360;
    return math.min(d, 360 - d).toDouble();
  }

  /// The loaded picture closest to the car's angle, or null when there are
  /// none yet.
  ui.Image? get nearest {
    ui.Image? best;
    var least = double.infinity;
    _images.forEach((a, image) {
      final away = _away(a, _angle);
      if (away < least) {
        least = away;
        best = image;
      }
    });
    return best;
  }

  /// The most useful picture still to load.
  int? _next() {
    int? best;
    var least = double.infinity;
    for (var a = 0; a < 360; a++) {
      if (_images.containsKey(a) || _busy.contains(a)) continue;
      final coarse = a % _coarse == 0;
      final away = _away(a, _angle);
      if (!coarse && away > _near) continue;
      final rank = coarse ? away : 360 + _away(a, _angle + _way * _near / 3);
      if (rank < least) {
        least = rank;
        best = a;
      }
    }
    return best;
  }

  Future<void> _load() async {
    _running++;
    try {
      for (int? a; !_disposed && (a = _next()) != null;) {
        _busy.add(a!);
        final path = paint.moveAsset(a);
        final buffer = path.startsWith('/')
            ? await ui.ImmutableBuffer.fromFilePath(path)
            : await rootBundle.loadBuffer(path);
        final codec = await ui.instantiateImageCodecFromBuffer(buffer);
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        _busy.remove(a);
        if (_disposed) {
          image.dispose();
          return;
        }
        _images[a] = image;
        notifyListeners();
      }
    } catch (e) {
      // Without them the car turns in bigger steps, which still works.
      debugPrint('Turn pictures: $e');
    } finally {
      _running--;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    super.dispose();
  }
}
