# Steering Wheel Buttons Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the driver give any steering wheel button a press action and a hold action that work in every app.

**Architecture:** An Android accessibility service (or the launcher window when the permission is off) swallows only mapped keys and forwards down/up events to Dart. Dart times press and hold, then runs the action with the launcher's existing services.

**Tech Stack:** Flutter, Kotlin, SharedPreferences. No new packages.

**Spec:** docs/superpowers/specs/2026-12-16-steering-wheel-buttons-design.md

## Global Constraints

- A hold is 600 ms. The learning dialog gives up after 10 seconds.
- A button without an action is passed on unchanged. So is every button while Dart is not listening.
- The service requests key events only (`canRetrieveWindowContent` false).
- The button list starts empty.
- Min SDK is 24.
- The working tree holds unrelated unfinished work: touch only the files below and do not commit unless the owner asks.

## Review Focus

1. Repeated key-down events, or a lost key-up: one action per press, and the next press still works.
2. A mapped app that was uninstalled: show a message, do not throw.
3. Pressing Radio several times: one radio screen, not a stack.
4. Damaged saved data: an empty list, and the launcher still starts.
5. Learning dialog closed by any route (Home, Cancel, timeout): learning stops, so keys are not swallowed.

---

### Task 1: Button model, names and press/hold timing

**Files:** Create `lib/services/wheel_buttons.dart`; modify `lib/services/settings.dart`; test `test/wheel_buttons_test.dart`

**Produces:**
- `enum WheelAction { dashboard, nav, music, radio, phone, camera, next, previous, playPause, volumeUp, volumeDown, mute, answer, hangUp, voice, goHome, goWork, theme }` with `label`, `group`, `icon`
- `class WheelButton { String id, name; String? press, hold; }`. An action is a `WheelAction.name` or `app:<package>|<label>`.
- `String wheelActionLabel(String? action)`, `String wheelKeyName(int keyCode, int scanCode)`
- `class WheelPresser(void Function(String id, bool hold) onFire)` with `down(String id, {required bool hasHold})`, `up(String id)`
- `AppSettings.wheelButtons` (`List<WheelButton>` getter and setter)

- [ ] Write failing tests: no hold action fires on down; hold action fires `false` on release before 600 ms and `true` at 600 ms, once; repeated downs fire once; lost up recovers on the next press after the timer; buttons round-trip; `'not json'` loads as `[]`; `wheelKeyName(87, 0) == 'Next'`, `wheelKeyName(0, 312) == 'Button 312'`.
- [ ] Run `flutter test test/wheel_buttons_test.dart`; expect a compile failure.
- [ ] Implement, rerun, expect PASS.

### Task 2: Actions

**Files:** Create `lib/services/wheel_actions.dart`; modify `lib/services/more_bridge.dart`, `lib/services/native_bridge.dart`, `lib/services/radio_service.dart`, `lib/screens/camera_screen.dart`; test `test/wheel_actions_test.dart`

**Produces:**
- `WheelActions.start()`, `Future<String?> WheelActions.run(String action)` returning a message only when something could not be done
- `goToDashboard()` in `lib/services/wheel_actions.dart`: pops to the first route unless `ReverseCamera.isOpen && ReverseWatch.instance.reversing`
- `PhoneCall.answerIndex`, `PhoneCall.hangUpIndex` (-1 when absent; "Send message" is not "end")
- `NativeBridge.mediaCommand('toggle')`, `NativeBridge.onHome(VoidCallback)`

- [ ] Write failing tests: screen actions bring the launcher forward, return to the dashboard, then open one screen (Radio twice leaves one radio route); Home keeps the camera while reversing; mute twice restores volume; volume changes one step and stays in range; answer and hang up press the right index; an uninstalled app returns `'<label> isn\'t installed any more'`; a non-favourite station queues as `[station, ...favourites]`.
- [ ] Run the test, expect failure. Implement, rerun, expect PASS.

### Task 3: Android side

**Files:** Create `WheelKeyService.kt`, `res/xml/wheel_keys.xml`, `res/values/strings.xml`; modify `MainActivity.kt`, `MusicService.kt`, `AndroidManifest.xml`; create `lib/services/wheel_bridge.dart`; modify `lib/main.dart`

**Produces:**
- Method channel `car_launcher/wheel`: `setKeys {ids}`, `learn {on}`, `enabled` -> bool, `openSettings`
- Event channel `car_launcher/wheelKeys`: `{id, keyCode, scanCode, down}`; id is `k<keyCode>`, or `s<scanCode>` when the key code is 0
- Dart `WheelBridge` wrapping those, with `start()` joining Tasks 1 and 2

- [ ] `WheelKeys.handle(KeyEvent): Boolean` swallows only mapped or learning keys while Dart listens. An up follows the decision made for its down. Repeats are swallowed but not sent.
- [ ] `MainActivity.dispatchKeyEvent` uses it only while the service is not connected. `onPause` ends learning. `onNewIntent` with `CATEGORY_HOME` calls `home` on the system channel.
- [ ] `MusicService.skip`: the 3-second restart applies only when the item is not a stream.
- [ ] `flutter build apk --debug` succeeds.

### Task 4: Settings page

**Files:** Create `lib/screens/steering_wheel_page.dart`; modify `lib/screens/settings_screen.dart`; test `test/steering_wheel_page_test.dart`

**Produces:** `SteeringWheelPage`, `SettingsSection.wheel('Steering wheel', ...)` after `car`. Wide screens use 6 tile columns so 11 tiles stay on two rows.

- [ ] Write failing widget tests: empty list text; permission row only when off; add flow from key event to saved action; a known key opens for editing; 10-second timeout shows "No button received"; closing the dialog turns learning off; remove deletes the button.
- [ ] Run, expect failure. Implement following the approved mockup, rerun, expect PASS.
- [ ] Look at the generated settings screenshots for overflow.

### Task 5: Check the whole thing

- [ ] `flutter analyze` has no new issues and `flutter test` passes.
- [ ] On an emulator with `adb shell input keyevent`: permission on and off, a mapped key over another app, an unmapped key passing through, Home from Settings, Previous on the radio after 3 seconds.
