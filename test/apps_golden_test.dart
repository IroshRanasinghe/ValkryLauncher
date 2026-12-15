// App drawer with groups.
import 'dart:convert';

import 'package:car_launcher/screens/apps_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

// Simple generated PNGs stand in for app icons.
final _png = {
  'orange': base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAACJklEQVR4nO2dTW6DMBgFTcQl2t60rN2btj1GuukqCmDin/dsz6wjQ2b4TKQoIQQAAJiVpcVB7p/v99Apy9dPVUfVFu9ZessYRRccUXrtGEUWmUl86RC3kMnM8ku8/6wAs8sv4eGl8UF8uS3p8gQgv6yfSwGQX95TcgDkXyPVV/anIMgjKQBX/2ukeDsNgPw8zvwdBkB+GY48cg8QsxuAq78sez6ZADEEcAzA9lOHZ16ZADEEcAvA9lOXR79MgBgCiCGAGAKIWUNvxO/f09dsH2+hE9ZhpO+93jzGOpT4ozVMQ9yGll9zvaEDxEqyDCP4BYiVJZlF8AoQG8kxiuATIDaWYhLBI0AUyTCIoA8QxRLEx9cHmJzb1Fe/wXkwAWIIMG0Al+1HfD5MgBgCiCGAGAKIIYAYAoghgBgCTBvA7UvyTXM+TIAYAkwdYDPZhoTnwQSI0QfYxFMgPr4+gFKCOr5NAIUMA/leAVpKMZHvF6CFHCP5ngFqSjKT7xughixD+f4/0Nj+peV8YW4qvo8AzyTyGzExWz9y+74HTAIBxBBADAHcAtR+ZsrsLA9+mQAxBHAMwDZUh2demQAxBHANwDZUlj2fTICYwwBMQRmOPJ5OABHyOPOXtAUR4TVSvHEPEJMcgCm4RqqvSxNAhPKeLm9BRCjrJ0sm/7Sef2Fm3YSZhnwP2Z+CZo+wZL5/nik/wjPlZ4mxVJj2JttHzzGWybdYAAgj8wc5IshlUOtcnQAAAABJRU5ErkJggg==',
  ),
  'blue': base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAACKklEQVR4nO2dTW7CMBgFDeISPUVzv3bZ3s85RY8Bm64QSRz8857tmTVywkw+BwlBQgAAgFm5tDjI59f9Hjpl/b1UdVRt8Z6lt4xRdMERpdeOUWSRmcSXDnENmcwsv8T7zwowu/wSHt4aH8SX25JOTwDyy/o5FQD55T0lB0D+OVJ9ZX8KgjySAnD1v0eKt8MAyM/jyN9uAOSXYc8j9wAxmwG4+suy5ZMJEEMAxwBsP3V45ZUJEEMAtwBsP3V59ssEiCGAGAKIIYCYW+iM+BP+jl6zfIeP0Am3UaRvvd49xm0k8XtruIa4jiy/5npDB4iVZDlGsAsQK0tyi2AVIDaS4xTBJkBsLMUlgkWAKJLhEEEeIIolqI8vDzA715mvPofzYALEEGDWAC7bj/p8mAAxBBBDADEEEEMAMQQQQwAxBJg1gNuX5IvofJgAMQSYOcBisg0pz4MJECMPsIinQH18eQClBLV8mwAKGQ7yrQK0lOIi3y5ACzlO8i0D1JTkJt82QA1ZjvLtf6Cx/EvL+cLcVXwXAV5J5DdiYpaO5HZ9D5gFAoghgBgCuAWo/cyU2Vmf/DIBYgjgGIBtqA6vvDIBYgjgGoBtqCxbPpkAMbsBmIIy7Hk8nAAi5HHkL2kLIsJ7pHjjHiAmOQBTcI5UX6cmgAjlPZ3egohQ1k+WTP5pPf/CzLoJMw35HrI/Bc0eYc18/zxTfoRnys8SY60w7U22j55jrJNvsQAQRuYBBsHIe5stjBQAAAAASUVORK5CYII=',
  ),
};

Map<String, Object> _app(
  String label,
  String pkg, {
  bool system = true,
  int category = -1,
}) => {
  'label': label,
  'package': pkg,
  'icon': _png[system ? 'blue' : 'orange']!,
  'system': system,
  'category': category,
};

void main() {
  setUpAll(loadFonts);

  testWidgets('app drawer', (t) async {
    await shoot(
      t,
      'apps',
      prefs: {
        'hiddenApps': ['com.example.service'],
      },
      apps: [
        _app('Calendar', 'com.google.android.calendar'),
        _app('Camera', 'com.android.camera2'),
        _app('Car Scanner', 'com.ovz.carscanner', system: false),
        _app('Chrome', 'com.android.chrome'),
        _app('Clock', 'com.google.android.deskclock'),
        _app('Contacts', 'com.android.contacts'),
        _app('Files', 'com.google.android.documentsui'),
        _app('FM Radio', 'com.android.fmradio'),
        _app('Gmail', 'com.google.android.gm'),
        _app('Maps', 'com.google.android.apps.maps', category: 6),
        _app('Phone', 'com.google.android.dialer'),
        _app('Photos', 'com.google.android.apps.photos'),
        _app('Service tool', 'com.example.service'),
        _app('Settings', 'com.android.settings'),
        _app('Spotify', 'com.spotify.music', system: false, category: 1),
        _app('Waze', 'com.waze', system: false, category: 6),
        _app('YouTube', 'com.google.android.youtube'),
        _app('YT Music', 'com.google.android.apps.youtube.music'),
        _app('Zlink', 'com.zjinnova.zlink', system: false),
      ],
      screen: const AppsScreen(),
    );
  });
}
