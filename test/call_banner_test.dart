// Incoming-call banner over the home screen.
import 'package:car_launcher/screens/home_screen.dart';
import 'package:car_launcher/widgets/call_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('incoming call', (t) async {
    markCallsMocked();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
          const EventChannel('car_launcher/calls'),
          MockStreamHandler.inline(
            onListen: (_, sink) => sink.success({
              'key': 'call1',
              'caller': 'Amma',
              'text': 'Incoming call · 077 123 4567',
              'actions': ['Decline', 'Answer'],
              'chronometer': false,
            }),
          ),
        );
    await shoot(
      t,
      'call_banner',
      prefs: {'layout': 'calm'},
      screen: const Stack(
        children: [
          HomeScreen(night: true),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(child: Center(child: CallBanner())),
          ),
        ],
      ),
    );
  });
}
