import 'dart:io';

import 'package:flutter/material.dart';

import '../services/extra_bridge.dart';
import '../services/settings.dart';
import '../widgets/dash_card.dart';

/// The driver's fuel QR code, full screen on white so it scans easily.
class FuelQrScreen extends StatelessWidget {
  const FuelQrScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => const FuelQrScreen()),
  );

  static Future<void> _choose() async {
    final path = await Extra.pickFuelQr();
    if (path != null) AppSettings.instance.fuelQrPath = path;
  }

  static Future<void> _remove(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Remove your fuel QR code?'),
        content: const Text('The original picture stays where it is.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    final path = AppSettings.instance.fuelQrPath;
    if (ok != true || path == null) return;
    AppSettings.instance.fuelQrPath = null;
    await Extra.deleteFile(path);
  }

  @override
  Widget build(BuildContext context) => Theme(
    // Always light: scanners need dark squares on white.
    data: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: accent, primary: accent),
    ),
    child: Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: AppSettings.instance,
          builder: (context, _) {
            final path = AppSettings.instance.fuelQrPath;
            return Stack(
              children: [
                Positioned.fill(child: path == null ? _empty() : _code(path)),
                Positioned(
                  top: 14,
                  right: 24,
                  child: Column(
                    spacing: 14,
                    children: [
                      IconButton.filledTonal(
                        iconSize: 30,
                        tooltip: 'Close',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(context),
                      ),
                      if (path != null) ...[
                        IconButton.filledTonal(
                          iconSize: 30,
                          tooltip: 'Change picture',
                          icon: const Icon(Icons.image_outlined),
                          onPressed: _choose,
                        ),
                        IconButton.filledTonal(
                          iconSize: 30,
                          tooltip: 'Remove',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => _remove(context),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  /// Pinch to zoom, for a photo or screenshot with the code small in it.
  Widget _code(String path) => InteractiveViewer(
    maxScale: 6,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 96, vertical: 16),
      child: Image.file(
        File(path),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const Center(
          child: Text(
            'This picture can\'t be shown. Choose it again.',
            style: TextStyle(fontSize: 20, color: Colors.black87),
          ),
        ),
      ),
    ),
  );

  Widget _empty() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.qr_code_2_rounded, size: 120, color: accent),
        const SizedBox(height: 12),
        const Text(
          'Keep your fuel QR code here',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Pick a screenshot or photo of it, then show it at the pump.',
          style: TextStyle(fontSize: 18, color: Colors.black54),
        ),
        const SizedBox(height: 22),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
            textStyle: const TextStyle(fontSize: 18),
          ),
          icon: const Icon(Icons.image_outlined),
          label: const Text('Choose picture'),
          onPressed: _choose,
        ),
      ],
    ),
  );
}
