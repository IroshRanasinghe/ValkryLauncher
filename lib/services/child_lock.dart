import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Ignores touches on the launcher until a grown-up unlocks it. Not saved:
/// the screen always starts unlocked, so a forgotten PIN can't lock anyone
/// out for good.
class ChildLock extends ValueNotifier<bool> with WidgetsBindingObserver {
  ChildLock._() : super(false);

  static final instance = ChildLock._();

  /// Before runApp(), so the Back button reaches the lock first.
  void start() => WidgetsBinding.instance.addObserver(this);

  void lock() => value = true;
  void unlock() => value = false;

  // Back does nothing while locked.
  @override
  Future<bool> didPopRoute() async => value;

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) => value;
}
