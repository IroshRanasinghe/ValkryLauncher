import 'dart:convert';

/// The cars there are pictures of (assets/cars/cars.json), and the buyer's
/// car inside a licence file. Plain Dart with no Flutter, so the launcher and
/// tool/licence_key.dart share exactly the same code.

/// One car of the list: a shape that stayed the same for some years.
class ListedCar {
  const ListedCar({
    required this.id,
    required this.brand,
    required this.model,
    required this.from,
    required this.to,
    required this.paints,
  });

  final String id, brand, model;

  /// First and last year of this shape.
  final int from, to;
  final List<String> paints;

  String get label => '$brand $model $from–$to';

  static List<ListedCar> parse(String json) => [
    for (final c in (jsonDecode(json) as Map)['cars'] as List)
      ListedCar(
        id: c['id'] as String,
        brand: c['brand'] as String,
        model: c['model'] as String,
        from: c['from'] as int,
        to: c['to'] as int,
        paints: [...(c['paints'] as List).cast<String>()],
      ),
  ];
}

/// The car a buyer told the seller about.
class BuyerCar {
  const BuyerCar({required this.id, this.year, this.paint});

  /// The [ListedCar] it is.
  final String id;
  final int? year;
  final String? paint;

  /// Reads what the seller typed, such as "Toyota Aqua 2012 white". Throws a
  /// [FormatException] that says what is missing.
  static BuyerCar find(String typed, List<ListedCar> cars) {
    final words = typed.toLowerCase().split(RegExp(r'[^a-z0-9]+'))
      ..removeWhere((w) => w.isEmpty);
    final text = ' ${words.join(' ')} ';
    final same = [
      for (final c in cars)
        if (text.contains(' ${c.model.toLowerCase()} ')) c,
    ];
    if (same.isEmpty) {
      throw FormatException(
        'That car is not in the list. The list has: '
        '${cars.map((c) => c.label).join(', ')}.',
      );
    }
    final year = words
        .where((w) => RegExp(r'^(19|20)\d\d$').hasMatch(w))
        .map(int.parse)
        .firstOrNull;
    if (year == null) {
      throw const FormatException('Add the year, such as 2012.');
    }
    final car = same.where((c) => year >= c.from && year <= c.to).firstOrNull;
    if (car == null) {
      throw FormatException(
        'There is no picture for $year. The list has: '
        '${same.map((c) => c.label).join(', ')}.',
      );
    }
    final paint = words
        .map((w) => w == 'gray' ? 'grey' : w)
        .where(car.paints.contains)
        .firstOrNull;
    if (paint == null) {
      throw FormatException('Add a colour: ${car.paints.join(', ')}.');
    }
    return BuyerCar(id: car.id, year: year, paint: paint);
  }
}

/// What the seller sends: the licence key, and below it the buyer's car.
///
///     7KQ2-M9XT-…
///     Car: toyota_aqua_2011
///     Year: 2012
///     Paint: white
///
/// The car isn't part of the signed key: it only picks a picture, and keys
/// without one stay as they were.
class LicenceFile {
  const LicenceFile(this.key, this.car);

  final String key;
  final BuyerCar? car;

  static final _line = RegExp(
    r'^[ \t]*(car|year|paint)[ \t]*:[ \t]*(\S*)[ \t]*\r?$',
    caseSensitive: false,
    multiLine: true,
  );

  static LicenceFile read(String text) {
    final found = {
      for (final m in _line.allMatches(text))
        m[1]!.toLowerCase(): m[2]!.toLowerCase(),
    };
    final id = found['car'] ?? '';
    return LicenceFile(
      text.replaceAll(_line, ''),
      id.isEmpty
          ? null
          : BuyerCar(
              id: id,
              year: int.tryParse(found['year'] ?? ''),
              paint: found['paint'],
            ),
    );
  }

  String write() => [
    key,
    if (car case final c?) ...[
      'Car: ${c.id}',
      if (c.year != null) 'Year: ${c.year}',
      if (c.paint != null) 'Paint: ${c.paint}',
    ],
    '',
  ].join('\n');
}
