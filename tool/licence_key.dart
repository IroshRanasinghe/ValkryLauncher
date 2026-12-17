// Makes the licence key for one unit.
//
//   dart run tool/licence_key.dart 7KQ2-M9XT
//   dart run tool/licence_key.dart 7KQ2-M9XT "Toyota Aqua 2012 white"
//
// The second way puts the customer's car in the file, so the launcher shows it
// as soon as they open the file. Without a car it asks for one. The cars it
// knows are in assets/cars/cars.json. Launcher 1.0.5 and older can't open a
// file with a car in it: the customer has to update first.
//
// The customer reads the code from the launcher (Settings → App → Licence,
// or the screen after the trial). The key is shown and also saved as a text
// file to send to them: they open it in the launcher instead of typing it.
// The same code always gives the same key, so a lost key can be made again.
//
//   dart run tool/licence_key.dart --setup
//
// Run once, before the first licensed release. In ~/car_launcher_keys it makes
//   licence_private.json  makes keys. Never leaves this computer.
//   licence_public.json   checks keys. tool/release.sh builds it into the app.
// BACK THAT FOLDER UP and share it with nobody. With another private key,
// every key already sold stops working.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:car_launcher/services/car_list.dart';
import 'package:car_launcher/services/licence_code.dart';

const _privateField = 'LICENCE_PRIVATE_KEY';
const _publicField = 'LICENCE_PUBLIC_KEY';

Never _stop(String message) {
  stderr.writeln(message);
  exit(1);
}

/// The customer's car from the command line, or asked for. Null for none.
BuyerCar? _car(String? typed) {
  final cars = ListedCar.parse(
    File.fromUri(
      Platform.script.resolve('../assets/cars/cars.json'),
    ).readAsStringSync(),
  );
  if (typed != null) {
    try {
      return BuyerCar.find(typed, cars);
    } on FormatException catch (e) {
      _stop('${e.message} No key was made.');
    }
  }
  if (!stdin.hasTerminal) return null;
  stdout.writeln('Cars: ${cars.map((c) => c.label).join(', ')}');
  while (true) {
    stdout.write('Car, year and colour (or just Enter for no car): ');
    final line = stdin.readLineSync()?.trim() ?? '';
    if (line.isEmpty) return null;
    try {
      return BuyerCar.find(line, cars);
    } on FormatException catch (e) {
      stdout.writeln(e.message);
    }
  }
}

Future<void> main(List<String> args) async {
  final folder = '${Platform.environment['HOME']}/car_launcher_keys';
  final private = File('$folder/licence_private.json');
  final public = File('$folder/licence_public.json');
  if (args.isEmpty || args.length > 2) {
    _stop(
      'Use: dart run tool/licence_key.dart <unit code> '
      '"Toyota Aqua 2012 white"',
    );
  }
  if (args.first == '--setup') {
    for (final f in [private, public]) {
      if (f.existsSync()) {
        _stop('${f.path} is already there. Nothing was changed.');
      }
    }
    private.parent.createSync(recursive: true);
    final r = Random.secure();
    final key = base64Url.encode([for (var i = 0; i < 32; i++) r.nextInt(256)]);
    private.createSync();
    Process.runSync('chmod', ['600', private.path]);
    private.writeAsStringSync('${jsonEncode({_privateField: key})}\n');
    public.writeAsStringSync(
      '${jsonEncode({_publicField: await publicKeyOf(key)})}\n',
    );
    stdout.writeln('Made the licence keys in $folder. Back it up now.');
    return;
  }
  if (!private.existsSync()) {
    _stop('No keys yet. First run: dart run tool/licence_key.dart --setup');
  }
  final code = cleanCode(args.first);
  if (!isUnitCode(code)) {
    _stop(
      '"${args.first}" isn\'t a unit code. It has 8 characters, like '
      '${groupCode(unitCodeFor('example'))}. Ask the customer to check it.',
    );
  }
  final car = _car(args.length == 2 ? args[1] : null);
  final secret =
      (jsonDecode(private.readAsStringSync()) as Map)[_privateField] as String;
  final key = groupCode(await licenceKeyFor(code, secret));
  final file = File('$folder/sold/${groupCode(code)}.txt');
  file.parent.createSync(recursive: true);
  final text = LicenceFile(key, car).write();
  file.writeAsStringSync(text);
  stdout.write(text);
  stdout.writeln('Saved as ${file.path}: send the customer that file.');
}
