import 'package:flutter/material.dart';

import 'screens/camera_screen.dart';
import 'screens/home_screen.dart';
import 'screens/hybrid_screen.dart';
import 'screens/licence_screen.dart';
import 'screens/media_screen.dart';
import 'screens/phone_screen.dart';
import 'screens/trips_screen.dart';
import 'services/volume.dart';
import 'services/voice_pack.dart';
import 'services/welcome_voice.dart';
import 'services/app_nav.dart';
import 'services/auto_brightness.dart';
import 'services/floating_speed.dart';
import 'services/speed_volume.dart';
import 'services/car_link.dart';
import 'services/car_start.dart';
import 'services/child_lock.dart';
import 'services/problem_log.dart';
import 'services/app_update.dart';
import 'services/drive_notices.dart';
import 'services/headlights.dart';
import 'services/licence.dart';
import 'services/phone_link.dart';
import 'services/remote_config.dart';
import 'services/drive_tracker.dart';
import 'services/settings.dart';
import 'services/speed_limits.dart';
import 'services/tpms.dart';
import 'services/trip_log.dart';
import 'services/weather_service.dart';
import 'services/wheel_bridge.dart';
import 'widgets/message_popup.dart';
import 'widgets/call_banner.dart';
import 'widgets/child_lock_overlay.dart';
import 'widgets/dash_card.dart';
import 'widgets/volume_popup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ProblemLog.start();
  ChildLock.instance.start();
  await AppSettings.load();
  await RemoteConfig.instance.load();
  await Licence.instance.load();
  builtinApps['builtin:music'] = (
    'Music player',
    'assets/icons/music.png',
    (_) => const MediaScreen(),
  );
  builtinApps['builtin:radio'] = (
    'Internet radio',
    'assets/icons/radio.png',
    (_) => const MediaScreen(tab: MediaTab.radio),
  );
  builtinApps['builtin:phone'] = (
    'Phone',
    'assets/icons/phone.png',
    (_) => const PhoneScreen(),
  );
  builtinApps['builtin:trips'] = (
    'Trips & fuel',
    'assets/icons/trips.png',
    (_) => const TripsScreen(),
  );
  builtinApps['builtin:hybrid'] = (
    'Hybrid',
    'assets/icons/hybrid.png',
    (_) => const HybridScreen(),
  );
  builtinApps['builtin:camera'] = (
    'Reverse camera',
    'assets/icons/camera.png',
    (_) => const CameraScreen(),
  );
  // Full-screen, like a car head unit; system bars appear on swipe.
  AppSettings.instance.applyFullScreen();
  runApp(const CarLauncherApp());
  DriveTracker.instance.start(ask: AppSettings.instance.setupSeen);
  WeatherService.instance.start();
  CarStart.init();
  CarLink.instance.start();
  Headlights.instance.start();
  Tpms.instance.start();
  TripLog.instance.start();
  SpeedLimits.instance.start();
  DriveNotices.instance.start();
  UpdateWatch.start();
  PhoneLink.start();
  SpeedVolume.instance.start();
  FloatingSpeed.start();
  AutoBrightness.start();
  MessageSettingsSync.start();
  ReverseCamera.start();
  WheelBridge.start();
  Licence.instance.start();
  RemoteConfig.instance.start();
  // Once the welcome screen is gone.
  Future<void>.delayed(const Duration(seconds: 15), LicenceScreen.remind);
  // The welcome voice is downloaded once, the first time there's internet.
  Future<void>.delayed(const Duration(seconds: 30), VoicePack.ensure);
  VolumeControl.start();
}

class CarLauncherApp extends StatelessWidget {
  const CarLauncherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppSettings.instance,
        WeatherService.instance,
        Headlights.instance,
        Licence.instance,
      ]),
      builder: (context, _) {
        final night = switch (AppSettings.instance.theme) {
          ThemeChoice.day => false,
          ThemeChoice.night => true,
          ThemeChoice.auto => WeatherService.instance.isNight,
          // The headlights when the launcher can tell; otherwise the head
          // unit's night mode, which most units tie to them. It arrives as
          // Android's dark mode.
          ThemeChoice.followCar =>
            Headlights.instance.on ??
                MediaQuery.platformBrightnessOf(context) == Brightness.dark,
        };
        return MaterialApp(
          title: 'Car Launcher',
          navigatorKey: appNavigator,
          debugShowCheckedModeBanner: false,
          themeMode: night ? ThemeMode.dark : ThemeMode.light,
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          home: Licence.instance.locked
              ? const LicenceScreen()
              : HomeScreen(night: night),
          // Incoming calls show over every launcher screen, and can be
          // answered while the child lock is on.
          // A tap anywhere stops the welcome voice.
          builder: (context, child) => Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => WelcomeVoice.stop(),
            child: Stack(
              children: [
                ?child,
                const Positioned(
                  top: 0,
                  bottom: 0,
                  right: 20,
                  child: Center(child: VolumePopup()),
                ),
                const Positioned.fill(child: ChildLockOverlay()),
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(child: Center(child: CallBanner())),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  ThemeData _theme(Brightness b) => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: accent,
      brightness: b,
      primary: accent,
    ),
    scaffoldBackgroundColor: b == Brightness.dark
        ? const Color(0xFF0B0F17)
        : const Color(0xFFF3F5F8),
  );
}
