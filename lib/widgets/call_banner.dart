import 'dart:async';

import 'package:flutter/material.dart';

import '../services/more_bridge.dart';
import 'dash_card.dart';

/// Large incoming / ongoing call banner with the dialer's own buttons
/// (Answer, Decline, Hang up...). Sits above every launcher screen.
class CallBanner extends StatefulWidget {
  const CallBanner({super.key});

  @override
  State<CallBanner> createState() => _CallBannerState();
}

class _CallBannerState extends State<CallBanner> {
  final _calls = <String, PhoneCall>{};
  StreamSubscription<Map<String, dynamic>>? _sub;
  bool _small = false;

  @override
  void initState() {
    super.initState();
    _sub = More.calls.listen((e) {
      if (!mounted) return;
      setState(() {
        final key = e['key'] as String;
        if (e['removed'] == true) {
          _calls.remove(key);
          if (_calls.isEmpty) _small = false;
        } else {
          final c = PhoneCall.fromMap(e);
          // A new ringing call always shows full size.
          if (!c.inProgress) _small = false;
          _calls[key] = c;
        }
      });
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  static Color? _colorFor(String label) {
    final l = label.toLowerCase();
    if (RegExp(r'answer|accept|pick').hasMatch(l)) {
      return const Color(0xFF2ECC71);
    }
    if (RegExp(r'decline|reject|hang|end|dismiss').hasMatch(l)) return alertRed;
    return null;
  }

  static IconData _iconFor(String label) {
    final l = label.toLowerCase();
    if (RegExp(r'answer|accept|pick').hasMatch(l)) return Icons.call_rounded;
    if (RegExp(r'decline|reject|hang|end').hasMatch(l)) {
      return Icons.call_end_rounded;
    }
    if (l.contains('speaker')) return Icons.volume_up_rounded;
    if (l.contains('mute')) return Icons.mic_off_rounded;
    if (l.contains('message') || l.contains('reply')) {
      return Icons.message_rounded;
    }
    return Icons.touch_app_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final call = _calls.values.lastOrNull;
    final t = Theme.of(context).textTheme;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: call == null
          ? const SizedBox.shrink()
          : Padding(
              key: ValueKey('${call.key}$_small'),
              padding: const EdgeInsets.only(top: 10),
              child: Material(
                elevation: 12,
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(28),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => More.openCall(call.key),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: _small ? 8 : 16,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: _small ? 20 : 30,
                          backgroundColor: const Color(0xFF2ECC71),
                          child: Icon(
                            call.inProgress
                                ? Icons.phone_in_talk_rounded
                                : Icons.ring_volume_rounded,
                            color: Colors.white,
                            size: _small ? 22 : 30,
                          ),
                        ),
                        const SizedBox(width: 16),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 300),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                call.caller.isEmpty
                                    ? 'Phone call'
                                    : call.caller,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style:
                                    (_small ? t.titleMedium : t.headlineSmall)
                                        ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              if (!_small)
                                Text(
                                  call.text.isEmpty
                                      ? (call.inProgress
                                            ? 'On call'
                                            : 'Incoming call')
                                      : call.text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.titleMedium,
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 20),
                        for (
                          var i = 0;
                          i < call.actions.length && i < 3;
                          i++
                        ) ...[
                          if (i > 0) const SizedBox(width: 10),
                          _ActionButton(
                            label: call.actions[i],
                            icon: _iconFor(call.actions[i]),
                            color: _colorFor(call.actions[i]),
                            small: _small,
                            onTap: () => More.callAction(call.key, i),
                          ),
                        ],
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: _small ? 'Bigger' : 'Smaller',
                          icon: Icon(
                            _small
                                ? Icons.unfold_more_rounded
                                : Icons.unfold_less_rounded,
                          ),
                          onPressed: () => setState(() => _small = !_small),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.small,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color? color;
  final bool small;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (small) {
      return IconButton.filled(
        tooltip: label,
        style: IconButton.styleFrom(backgroundColor: color),
        icon: Icon(icon, color: color == null ? null : Colors.white),
        onPressed: onTap,
      );
    }
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: color == null ? null : Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      icon: Icon(icon),
      label: Text(label),
      onPressed: onTap,
    );
  }
}
