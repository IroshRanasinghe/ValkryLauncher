import 'dart:async';

import 'package:flutter/material.dart';

import '../services/extra_bridge.dart';
import '../services/native_bridge.dart';
import '../services/settings.dart';
import 'dash_card.dart';

/// Keeps the notification listener's message settings in step.
class MessageSettingsSync {
  MessageSettingsSync._();

  static void start() {
    void sync() => Extra.setMessageSettings(
      popup: AppSettings.instance.messagePopups,
      read: AppSettings.instance.messageRead,
    );
    AppSettings.instance.addListener(sync);
    sync();
  }
}

/// Shows the latest message for a few seconds. Tap to open the chat.
class MessagePopup extends StatefulWidget {
  const MessagePopup({super.key});

  @override
  State<MessagePopup> createState() => _MessagePopupState();
}

class _MessagePopupState extends State<MessagePopup> {
  StreamSubscription<Map<String, dynamic>>? _sub;
  Map<String, dynamic>? _msg;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _sub = Extra.messages.listen((m) {
      if (!mounted) return;
      setState(() => _msg = m);
      _hide?.cancel();
      _hide = Timer(const Duration(seconds: 10), () {
        if (mounted) setState(() => _msg = null);
      });
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _msg;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: m == null ? const SizedBox.shrink() : _card(context, m),
    );
  }

  Widget _card(BuildContext context, Map<String, dynamic> m) {
    final app = NativeBridge.findApp(m['package'] as String?);
    return Material(
      key: ValueKey(m['key']),
      elevation: 8,
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Extra.openMessage(m['key'] as String);
          setState(() => _msg = null);
        },
        child: Container(
          width: 460,
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: accent, width: 5)),
          ),
          child: Row(
            children: [
              app == null
                  ? Icon(Icons.chat_bubble_rounded, color: accent, size: 36)
                  : Image.memory(app.icon, width: 40, height: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      m['sender'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      m['text'] as String,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(() => _msg = null),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
