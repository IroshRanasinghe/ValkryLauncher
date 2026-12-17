import 'package:flutter/material.dart';

/// A radio station's logo, or its initials on a colour of its own.
class StationLogo extends StatelessWidget {
  const StationLogo(this.name, this.url, {super.key, required this.size});

  final String name, url;
  final double size;

  static const _colours = [
    Color(0xFF2E7D32),
    Color(0xFFC2185B),
    Color(0xFF6A3FB5),
    Color(0xFF1769AA),
    Color(0xFFB23C17),
    Color(0xFF00796B),
    Color(0xFF8D5A00),
    Color(0xFF455A9C),
  ];

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.22),
    child: SizedBox.square(
      dimension: size,
      child: url.startsWith('http')
          ? Image.network(
              url,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              frameBuilder: (_, child, frame, _) => frame == null
                  ? _initials()
                  : ColoredBox(color: Colors.white, child: child),
              errorBuilder: (_, _, _) => _initials(),
            )
          : _initials(),
    ),
  );

  Widget _initials() {
    final words = name.split(RegExp(r'\s+'));
    return ColoredBox(
      color: _colours[name.runes.fold(0, (a, b) => a + b) % _colours.length],
      child: Center(
        child: Text(
          // Whole letters, also in Sinhala and Tamil.
          words.first.characters.take(2).toString(),
          textScaler: TextScaler.noScaling,
          maxLines: 1,
          style: TextStyle(
            fontSize: size * 0.4,
            height: 1.2,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
