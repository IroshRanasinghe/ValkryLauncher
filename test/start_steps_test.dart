import 'package:car_launcher/services/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<AppSettings> load(Map<String, Object> saved) async {
    SharedPreferences.setMockInitialValues(saved);
    await AppSettings.load();
    return AppSettings.instance;
  }

  test('a new player starts with every step off', () async {
    final s = await load({});
    expect([s.startMusic, s.startRadio, s.startNav, s.startEndHome], [
      false,
      false,
      false,
      false,
    ]);
  });

  test('the single choice of older versions becomes its switch', () async {
    var s = await load({'startAction': 'music'});
    expect([s.startMusic, s.startRadio, s.startNav], [true, false, false]);
    s = await load({'startAction': 'radio'});
    expect([s.startMusic, s.startRadio, s.startNav], [false, true, false]);
    s = await load({'startAction': 'nav'});
    expect([s.startMusic, s.startRadio, s.startNav], [false, false, true]);
  });

  test('music and radio are never both on', () async {
    final s = await load({'startAction': 'music'});
    s.startRadio = true;
    expect([s.startMusic, s.startRadio], [false, true]);
    s.startMusic = true;
    expect([s.startMusic, s.startRadio], [true, false]);
    s.startNav = true;
    expect(s.startMusic, isTrue, reason: 'navigation goes with either');
  });

  test('the radio remembers its last station', () async {
    final s = await load({});
    expect(s.radioLast, isNull);
    s.radioLast = {'name': 'Hiru FM', 'url': 'https://example.com/hiru'};
    expect(s.radioLast?['name'], 'Hiru FM');
  });
}
