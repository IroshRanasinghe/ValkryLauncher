import 'dart:async';

import 'package:flutter/material.dart';

import '../services/child_lock.dart';
import '../services/settings.dart';
import 'dash_card.dart';

/// Lies over every launcher screen while the child lock is on. The screen
/// below stays visible and live; only a long hold on the padlock (and the
/// PIN, when there is one) gets through.
class ChildLockOverlay extends StatefulWidget {
  const ChildLockOverlay({super.key});

  static const hold = Duration(seconds: 2);

  @override
  State<ChildLockOverlay> createState() => _ChildLockOverlayState();
}

class _ChildLockOverlayState extends State<ChildLockOverlay>
    with SingleTickerProviderStateMixin {
  late final _hold =
      AnimationController(vsync: this, duration: ChildLockOverlay.hold)
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) _held();
        });
  bool _askPin = false;
  bool _wrong = false;
  String _typed = '';
  Timer? _giveUp;

  @override
  void dispose() {
    _giveUp?.cancel();
    _hold.dispose();
    super.dispose();
  }

  void _held() {
    _hold.value = 0;
    if (AppSettings.instance.childPin.isEmpty) return _unlock();
    setState(() => _askPin = true);
    _waitForPin();
  }

  /// The keypad goes away again when nobody types.
  void _waitForPin() {
    _giveUp?.cancel();
    _giveUp = Timer(const Duration(seconds: 15), _close);
  }

  void _close() {
    _giveUp?.cancel();
    if (!mounted) return;
    setState(() {
      _askPin = _wrong = false;
      _typed = '';
    });
  }

  void _unlock() {
    _close();
    ChildLock.instance.unlock();
  }

  void _digit(String d) {
    _waitForPin();
    final pin = AppSettings.instance.childPin;
    setState(() {
      _wrong = false;
      _typed += d;
    });
    if (_typed.length < pin.length) return;
    if (_typed == pin) return _unlock();
    setState(() {
      _wrong = true;
      _typed = '';
    });
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: ChildLock.instance,
    builder: (context, locked, _) => !locked
        ? const SizedBox.shrink()
        : Material(
            type: MaterialType.transparency,
            child: Stack(
              children: [
                const Positioned.fill(
                  child: AbsorbPointer(child: SizedBox.expand()),
                ),
                Align(
                  alignment: _askPin ? Alignment.center : Alignment.topCenter,
                  child: SafeArea(child: _askPin ? _keypad() : _padlock()),
                ),
              ],
            ),
          ),
  );

  Widget _padlock() => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Listener(
      onPointerDown: (_) => _hold.forward(from: 0),
      onPointerUp: (_) => _hold.reset(),
      onPointerCancel: (_) => _hold.reset(),
      child: Semantics(
        button: true,
        label: 'Hold to unlock',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            children: [
              Positioned.fill(
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.75)),
              ),
              // Fills up while held.
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _hold,
                  builder: (_, _) => FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: _hold.value,
                    child: ColoredBox(color: accent),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_rounded, color: Colors.white),
                    SizedBox(width: 10),
                    Text(
                      'Child lock · hold to unlock',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _keypad() {
    final length = AppSettings.instance.childPin.length;
    Widget key(String label, VoidCallback onTap) => SizedBox(
      width: 92,
      height: 56,
      child: TextButton(
        onPressed: onTap,
        child: Text(
          label,
          style: const TextStyle(fontSize: 24, color: Colors.white),
        ),
      ),
    );
    return FittedBox(
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _wrong
                  ? 'Wrong PIN, try again'
                  : _typed.isEmpty
                  ? 'Enter the PIN'
                  : List.generate(
                      length,
                      (i) => i < _typed.length ? '●' : '○',
                    ).join(' '),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: _wrong ? alertRed : Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            for (final row in const ['123', '456', '789'])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final d in row.split('')) key(d, () => _digit(d)),
                ],
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 92),
                key('0', () => _digit('0')),
                key('✕', _close),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
