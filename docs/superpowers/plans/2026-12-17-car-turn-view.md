# Turn the Car Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the driver swipe the car round in Settings and keep the side they stop on on the home screen.

**Architecture:** A `CarSide` says which view to draw. `AppSettings.carAngle` stores it in degrees, `CarView` draws it, and a new `CarTurner` widget in Settings changes it with the turning animation.

**Tech Stack:** Flutter, SharedPreferences. No new packages. Python with Pillow and `art/cutout.swift` prepare the pictures on the Mac only.

**Spec:** docs/superpowers/specs/2026-12-17-car-turn-view-design.md

## Global Constraints

- Angles: 0 right side, 90 front, 180 left side, 270 rear. The default is 0.
- Turn order: right, front, left, rear, then right. Swiping left goes forward, swiping right goes back.
- Front and rear exist for `black` and `grey` only. Other paints turn between right and left.
- Every picture is 1200 × 474, with the tyres on the same ground line.
- The welcome screen and first-time setup always show the right side.
- No Hum3D pictures. Own photos behave as before.
- Touch only the files below. Do not commit unless the owner asks; the working tree holds unrelated changes.

## Review Focus

1. Several quick swipes during the animation: every swipe counts once and the last view stays (Task 3).
2. Front saved, then paint changed to blue and back to grey: right side on blue, front again on grey (Task 1).
3. An up or down drag that starts on the car: the page scrolls and the car does not turn (Task 3).
4. A saved angle with no view, such as 45: the right side, no error (Task 1).
5. An own photo with a saved front view: the photo shows unturned, without arrows (Tasks 2 and 3).

---

### Task 1: Pictures, sides and the saved angle

**Files:**
- Create: `art/turn_views.py`, `assets/cars/aqua_photo/{black,grey}_{front,rear}.webp`
- Modify: `art/CREDITS.md`, `lib/widgets/car_view.dart`, `lib/services/settings.dart`
- Test: `test/car_turn_test.dart`

**Interfaces, produces:**
- In `car_view.dart`: `enum CarSide { right(0, 'Right side'), front(90, 'Front'), left(180, 'Left side'), rear(270, 'Rear') }` with `int angle`, `String label`
- `List<CarSide> AquaPaint.sides` and `String AquaPaint.assetFor(CarSide side)`; left uses the same file as right
- `int AppSettings.carAngle` (getter and notifying setter, key `carAngle`) and `CarSide AppSettings.carSide`, the saved side when the current paint has it, otherwise `CarSide.right`

- [ ] **Step 1:** Write `art/turn_views.py`. It crops front and rear from the two multi-view renders in the project root (black already has transparency; grey goes through `art/cutout.swift`), drops alpha below 40, scales each car to 466 px high, centres it on a 1200 × 474 canvas with its top at y = 1, and saves WebP at quality 88. Crop boxes: black front (1008, 25, 1534, 455), black rear (20, 500, 540, 950), grey front (1005, 12, 1515, 445), grey rear (60, 438, 535, 850).
- [ ] **Step 2:** Run it and look at all four pictures: no background, no shadow, total under 0.5 MB. Add their source to `art/CREDITS.md`.
- [ ] **Step 3:** Write failing tests:

```dart
expect(aquaPaint('grey')!.sides, CarSide.values);
expect(aquaPaint('blue')!.sides, [CarSide.right, CarSide.left]);
// Every side of every paint has a file.
expect(File(paint.assetFor(side)).existsSync(), isTrue);
// Nothing saved; then 90 saved and settings loaded again.
expect(s.carSide, CarSide.right);
expect(s.carSide, CarSide.front);
// 90 saved: blue, then grey.
expect(s.carSide, CarSide.right);
expect(s.carSide, CarSide.front);
// 45 saved.
expect(s.carSide, CarSide.right);
```

- [ ] **Step 4:** Run `flutter test test/car_turn_test.dart`; expect a compile failure. Implement, rerun, expect PASS.

### Task 2: Draw each side on the home screen

**Files:** Modify `lib/widgets/car_view.dart`, `lib/screens/home_car.dart`, `lib/screens/premium_layouts.dart`; test `test/car_turn_test.dart`, `test/layouts_golden_test.dart`

**Interfaces:**
- Consumes: `CarSide`, `AquaPaint.assetFor`, `AppSettings.carSide`
- Produces: `CarView({..., CarSide side = CarSide.right})` and `CarStage({..., CarSide side = CarSide.right})`

Rules:
- Left is the right side drawn inside `Transform.flip(flipX: true)`, including `_MovingAqua`, so wheels and body tilt are mirrored. `CarStage` mirrors the night road too.
- Front and rear use `_Photo` moved by `motion.lift` only, with no pitch, wheels or night road.
- The shadow is 0.98 of the width on the sides and 0.47 on front and rear.
- An own photo ignores `side`.
- `HomeCar` and the car in `premium_layouts.dart` pass `AppSettings.instance.carSide`. The movement demo in Settings (`CarStage` in `settings_screen.dart`) keeps the right side, because front and rear have no wheel or tilt movement to show. The welcome and setup screens keep the default.

- [ ] **Step 1:** Write failing widget tests: with grey and 90 saved, `HomeCar` shows `grey_front.webp`; with 180 saved it shows `grey.webp` inside a horizontal flip; with an own photo and 90 saved, no Aqua picture is shown; `StartSplash` with 90 saved shows `grey.webp`; `CarView` for front with `CarMotion(wheelAngle: 1, pitch: 0.03, lift: 3)` has one `Image`, moved by 3 photo pixels at scale.
- [ ] **Step 2:** Run them, expect failure. Implement, rerun, expect PASS.
- [ ] **Step 3:** Add screenshot tests `home_aqua_front`, `home_aqua_left` and `home_aqua_rear` in grey, each by day and night. Run them and look at every picture: same ground line and size, shadow under the car.

### Task 3: Turn the car in Settings

**Files:** Create `lib/widgets/car_turner.dart`; modify `lib/screens/settings_screen.dart` (`_CarPage`, Car picture group); test `test/car_turn_test.dart`

**Interfaces:**
- Consumes: `CarView(side:)`, `AquaPaint.sides`, `AppSettings.carAngle`, `AppSettings.carSide`
- Produces: `class CarTurner extends StatefulWidget { const CarTurner({super.key, required this.night}); final bool night; }`

Rules:
- It replaces the `CarView` in the Car picture group when a built-in paint is shown. With an own photo the plain `CarView` stays.
- A horizontal drag turns one side for every 70 logical pixels. The arrows have the tooltips `Turn back` and `Turn forward`.
- Below the car: one dot per side, the side's label, and `Swipe to turn the car. The home screen keeps the side you stop on.`
- The angle is saved when the turn starts. The next turn counts from the saved side, not from the animation.
- Animation, 520 ms, `Cubic(.3, .1, .2, 1)`, direction `d` = 1 forward and -1 back: the old view goes to x = -22% · d, rotateY = -75° · d, opacity 0. The new view comes from x = 22% · d, rotateY = 75° · d, opacity 0. Perspective entry is 1 / 1100. A new turn replaces one still running.
- With `MediaQuery.disableAnimationsOf(context)` the view changes at once.
- All sides of the current paint are precached, so the first turn is not blank.

- [ ] **Step 1:** Write failing widget tests: four forward taps in grey save 90, 180, 270, 0; one back tap saves 270; blue goes 180 then 0; a 100 px left drag saves 90 and a right drag 270; three forward taps 50 ms apart save 270 and settle on `Rear` with one picture; a vertical drag on the car scrolls the page and leaves 0; a 20 px drag leaves 0; with an own photo there is no `CarTurner`; with animations disabled one `pump()` leaves one picture.
- [ ] **Step 2:** Run them, expect failure. Implement, rerun, expect PASS.
- [ ] **Step 3:** Add a screenshot test `settings_car_front` scrolled to the Car picture group, and look at it.

### Task 4: Final check

- [ ] Run `dart format` on the changed Dart files, `flutter analyze` (no new issues) and `flutter test` (the 127 tests from before plus the new ones pass).
- [ ] Run the app on a device or emulator if one is connected: turn the car, restart the app, and check the home screen keeps the side. If none is connected, report this as not checked.
