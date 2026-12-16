import 'package:flutter/material.dart';

import '../services/voice.dart';

/// Asks for a place or address and hands it to the navigation app, the same
/// way as saying "navigate to ...".
Future<void> searchPlace(BuildContext context) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final place = await showDialog<String>(
    context: context,
    builder: (_) => const _PlaceDialog(),
  );
  if (place == null || place.trim().isEmpty) return;
  final said = await Voice.run(NavigateTo(place.trim()));
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(said, style: const TextStyle(fontSize: 18))),
    );
}

class _PlaceDialog extends StatefulWidget {
  const _PlaceDialog();

  @override
  State<_PlaceDialog> createState() => _PlaceDialogState();
}

class _PlaceDialogState extends State<_PlaceDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Where to?'),
    // Keeps the buttons reachable above the keyboard on short screens.
    scrollable: true,
    content: SizedBox(
      width: 520,
      child: TextField(
        controller: _c,
        autofocus: true,
        textInputAction: TextInputAction.search,
        textCapitalization: TextCapitalization.words,
        style: const TextStyle(fontSize: 20),
        decoration: const InputDecoration(
          hintText: 'Street, town or a place name',
          prefixIcon: Icon(Icons.search_rounded),
        ),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _c.text),
        child: const Text('Navigate'),
      ),
    ],
  );
}
