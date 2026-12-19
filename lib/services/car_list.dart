/// The cars the launcher has pictures of, and the buyer's car inside a
/// licence file. Plain Dart with no Flutter, so the launcher and
/// tool/licence_key.dart share exactly the same list.
///
/// To add a car, see tool/new_car.dart.
library;

/// One built-in car: a shape that stayed the same for some years.
class ListedCar {
  const ListedCar({
    required this.id,
    required this.brand,
    required this.model,
    required this.from,
    required this.to,
    required this.folder,
    required this.wheels,
    required this.paints,
    this.endPaints = const {},
    this.turnPaints = const {},
    this.rims = false,
    this.lamps = false,
    this.colour,
    this.left = false,
    this.tyre,
  });

  /// Never changes once sold: licence files and settings keep it.
  final String id;
  final String brand, model;

  /// First and last year of this shape.
  final int from, to;

  /// Where its pictures are. Always there: `grey.webp`, the car's right side
  /// in grey, and `paint_mask.webp`, the same size, white where the car is
  /// painted.
  final String folder;

  /// Both wheels on `grey.webp`, as the left one's x, y and rim radius, then
  /// the right one's. x and the radius are shares of the picture's width, y of
  /// its height, as on the driver's own photo.
  final List<double> wheels;

  /// The paints the car came in, by their name in the launcher's paints and
  /// the maker's name for them, in the order they are offered.
  final Map<String, String> paints;

  /// Paints with photos from the front and rear too: `<paint>_front.webp`
  /// and `<paint>_rear.webp`.
  final Set<String> endPaints;

  /// Paints with photos all the way round: `<paint>_turn/` and
  /// `<paint>_move/`.
  final Set<String> turnPaints;

  /// Has `wheel_rim.webp` and its brakes, cut from the photo, so the wheels
  /// turn without a seam. Without them a round piece of the photo turns.
  final bool rims;

  /// Its lit lamps are measured (see car_lamps.dart).
  final bool lamps;

  /// The paint's colour, for a car whose pictures can't be repainted (a car
  /// file); null for a built-in car, whose paints are listed in the app.
  final int? colour;

  /// Has its own left-side picture (left.webp, pointing right like the
  /// right side) instead of the right side mirrored.
  final bool left;

  /// How much bigger the tyre is than the rim, for a car file measured from
  /// its photo: a car with tall tyre walls turns only its rim. Null for the
  /// usual share, MovingPhoto.tyre.
  final double? tyre;

  String get name => '$brand $model';
  String get label => from == 0
      ? name
      : from == to
      ? '$name $from'
      : '$name $from–$to';
}

/// The Toyota Aqua (NHP10): the first car, and the one used when a driver
/// chose a paint before there were other cars.
const toyotaAqua = ListedCar(
  id: 'toyota_aqua_2011',
  brand: 'Toyota',
  model: 'Aqua',
  from: 2011,
  to: 2021,
  folder: 'assets/cars/aqua_photo',
  // Measured on the 1200 × 474 photo.
  wheels: [191 / 1200, 381 / 474, 68 / 1200, 968 / 1200, 381 / 474, 68 / 1200],
  paints: {
    'blue': 'Blue metallic',
    'red': 'Super red V',
    'orange': 'Orange metallic',
    'yellow': 'Yellow',
    'lime': 'Lime green metallic',
    'plum': 'Purple metallic',
    'darkplum': 'Dark red mica',
    'white': 'Super white II',
    'silver': 'Silver metallic',
    'grey': 'Gray metallic',
    'black': 'Black mica',
  },
  endPaints: {'grey', 'black'},
  turnPaints: {'grey'},
  rims: true,
  lamps: true,
);

/// Every car the launcher has pictures of.
const builtInCars = <ListedCar>[toyotaAqua];

/// The car with [id]; the Aqua for none, as settings from before there were
/// other cars have none. Null for a car this version doesn't have.
ListedCar? listedCar(String? id) {
  if (id == null) return toyotaAqua;
  for (final c in builtInCars) {
    if (c.id == id) return c;
  }
  return null;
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
  static BuyerCar find(String typed, [List<ListedCar> cars = builtInCars]) {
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
        .where(car.paints.containsKey)
        .firstOrNull;
    if (paint == null) {
      throw FormatException('Add a colour: ${car.paints.keys.join(', ')}.');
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

/// The id of a car that came in a car file.
const fileCarId = 'file';

/// The first line of a car file's car.txt.
const carFileHeader = 'Car Launcher 3D car';

/// The car in a car file (made on the seller's Mac by
/// tool/car_turn/any_car.py and unpacked into [folder]), from its car.txt.
/// Null when [text] isn't one.
ListedCar? fileCar(String folder, String text) {
  final lines = text.split('\n').map((l) => l.trim()).toList();
  if (lines.isEmpty || lines.first != carFileHeader) return null;
  String? field(String key) {
    for (final l in lines) {
      if (l.startsWith('$key:')) return l.substring(key.length + 1).trim();
    }
    return null;
  }

  final name = field('Name');
  final wheels = field(
    'Wheels',
  )?.split(RegExp(r'\s+')).map(double.tryParse).whereType<double>().toList();
  final colour = int.tryParse(
    (field('Colour') ?? '').replaceFirst('#', ''),
    radix: 16,
  );
  final tyre = double.tryParse(field('Tyre') ?? '');
  if (name == null || name.isEmpty || wheels == null || wheels.length != 6) {
    return null;
  }
  final words = name.split(' ');
  final year = int.tryParse(field('Year') ?? '') ?? 0;
  return ListedCar(
    id: fileCarId,
    brand: words.first,
    model: words.skip(1).join(' '),
    from: year,
    to: year,
    folder: folder,
    wheels: wheels,
    paints: const {'car': 'As in the pictures'},
    endPaints: const {'car'},
    turnPaints: const {'car'},
    colour: 0xff000000 | (colour ?? 0x808080),
    left: true,
    tyre: tyre != null && tyre >= 1.1 && tyre <= 2.5 ? tyre : null,
  );
}
