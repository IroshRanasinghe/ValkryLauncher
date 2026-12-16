# Car 360° view: agent log

## Session 1 — 2026-12-17 — Check 3D Aqua model listings

**You (dispatching `web-fetch`):**

> Read these two pages:
> 1. https://hum3d.com/3d-models/toyota-prius-c-2012/
> 2. https://free3d.com/3d-model/toyota-prius-c-2015-3998.html
>
> For each report, quoting the page where possible: exact car/model year/chassis code, price, file formats offered (especially .blend, .fbx, .obj, .glb), licence name and whether it is royalty-free or editorial only, any statement about commercial use or about using rendered images in an app, polygon count, and whether body paint is a separate material. Say clearly what the page does not state. If a page fails to load, say so and do not guess.

**`web-fetch`:**

> Neither page could be read, so I have no model details, prices, formats or licence terms to report for either.
>
> 1. https://hum3d.com/3d-models/toyota-prius-c-2012/
>    - WebFetch returned HTTP 301 Moved Permanently to https://3dmodels.org/3d-models/toyota-prius-c-2012/ (the redirect was reported, not followed automatically).
>    - I fetched the redirect target. It returned HTTP 403 Forbidden, with no body retrieved.
>    - Final URL attempted: https://3dmodels.org/3d-models/toyota-prius-c-2012/
>    - This is a permanent failure. Sending the same URL again would fail the same way.
>
> 2. https://free3d.com/3d-model/toyota-prius-c-2015-3998.html
>    - WebFetch returned HTTP 403 Forbidden, with no body retrieved.
>    - This is a permanent failure. Sending the same URL again would fail the same way.
>
> Nothing is stated about the model name, year, chassis code, price, file formats (.blend, .fbx, .obj, .glb), licence, commercial use, polygon count or body paint material, because I could not read either page. I did not fill these gaps from memory.
>
> Both sites appear to block automated fetches. To get these details, open the pages in a browser, or supply the page text or licence text directly. The licence check matters for app use: verify the licence on each page before using any of these models in a shipped app.

Agent ID: `af8d4edcc9dd3812b`

## Session 2 — 2026-12-17 — Review of the finished four-side version

**You (dispatching `general-purpose`, model opus):**

> Review a finished Flutter feature before it is handed to its owner. Read-only: do not edit any file, commit, or use devices/emulators. You may run `flutter test test/car_turn_test.dart`, nothing heavier.
>
> Repo: /Users/iroshanaranasinghe/StudioProjects/car_launcher
> Diff to review (uncommitted work, so not in git history): .superpowers/sdd/2026-12-17-car-turn-view/review.diff
> Spec: docs/superpowers/specs/2026-12-17-car-turn-view-design.md
> Plan: docs/superpowers/plans/2026-12-17-car-turn-view.md
> Decisions made during the build: the `Ruling:` lines in .superpowers/sdd/2026-12-17-car-turn-view/progress.md
> Four new pictures are in assets/cars/aqua_photo/ ({black,grey}_{front,rear}.webp). Other uncommitted changes (pubspec.yaml, release/, .claude/) belong to the owner; ignore them.
>
> Check that the code does what the spec says, look for correctness bugs in the surrounding code paths (read the full files, not just the diff), and check each of these deliberately:
> 1. Several quick swipes during the animation: every swipe counts once and the last view stays.
> 2. Front saved, then paint changed to blue and back to grey: right side on blue, front again on grey.
> 3. An up or down drag that starts on the car: the page scrolls and the car does not turn.
> 4. A saved angle with no view, such as 45: the right side, no error.
> 5. An own photo with a saved front view: the photo shows unturned, without arrows.
> Also consider whether existing behaviour for drivers who never turn the car is unchanged, and whether the tests would really fail if the feature broke.
>
> Report: findings ranked most severe first, each with severity (Critical / Important / Minor), file:line, the concrete situation and what the driver would see. Then a "Declined to judge" list for behaviour you set aside. If something is fine, do not pad the report. State what you verified by running versus by reading.

**`general-purpose`:**

> **Verdict:** the code does what the spec says. I found no Critical or Important problems, only four Minor ones, and none of them needs to block the handover.
>
> ## Findings (all Minor)
>
> **1. Quick swipes make the picture snap, though every swipe counts.** `lib/widgets/car_turner.dart:74-86`
> - Every turn restarts the animation from 0 with the new side as the fully visible "from" picture.
> - If the driver swipes again about 50-200 ms into a turn, the half-faded incoming side jumps to full size and opacity in the centre. The side that was still leaving disappears.
> - The saved side is still correct. Only the motion flickers.
>
> **2. If the driver's own photo file is missing, the car can't be turned.** `lib/screens/settings_screen.dart:1378`, `lib/widgets/car_view.dart:443`
> - Both places check only that `carImagePath` is set. `CarView` (`car_view.dart:94`) also checks that the file exists, and falls back to the built-in Aqua.
> - This can happen when a settings backup is restored on another head unit, because `exportJson` includes `carImagePath` but not the photo.
> - The driver sees the built-in Aqua on its right side, with no arrows and no swipe, until they tap "Remove photo".
> - The paint picker was already hidden in this state before this change. Only the missing turning is new.
>
> **3. Some behaviour could break without a test failing.** `test/car_turn_test.dart`
> - **Own photo and night road:** the own-photo home test doesn't exercise `CarStage._side` (`car_view.dart:443`), because `CarView` ignores `side` for own photos anyway. If that guard were removed, a driver with an own photo and a saved front view would lose the night road, and one with a saved left view would see it mirrored. All tests would still pass.
> - **First-time setup and the driving effects preview:** no test checks that they stay on the right side with a saved angle. The spec's Testing section names first-time setup. By reading, both are correct, as they use the default side.
> - **Quick turns:** the test taps the arrows and does not swipe. Both call `_turn`, so the risk is low.
> - **Settings to home screen:** no single test swipes in Settings and then checks the home car. The two halves are tested separately.
>
> **4. The screenshot tests protect only this machine.** `.gitignore:50`
> - `test/goldens` is ignored, so a fresh checkout has no reference pictures for the new front, left, rear and turning screenshots. This is the repo's existing convention.
> - The `_Stage` change in `premium_layouts.dart` is covered only by these screenshots.
>
> ## The five checks
>
> | # | Result | Basis |
> |---|---|---|
> | 1. Quick swipes | Each counts once and the last side stays. See finding 1 for the flicker. | Test run with arrow taps; swipes by reading |
> | 2. Grey front, blue, grey | Right side on blue, front again on grey. The saved angle is not overwritten unless the driver turns the blue car. | Test run |
> | 3. Up or down drag on the car | The page scrolls and the angle stays 0. The test dragged downwards; upwards uses the same code. | Test run |
> | 4. Saved angle 45 | Right side, no error. The next turn continues from the right side. | Fallback by test run; next turn by reading |
> | 5. Own photo with saved front | Unturned, no arrows. | Settings by test run with angle 90; home by test run with 180, and 90 by reading |
>
> **Drivers who never turn the car:** the home screen is unchanged, by reading. The default is 0 (right side), with the same picture, shadow width and motion. The added wrappers do nothing at their default values. The only visible change is the new arrows, dots and hint in Settings → Car.
>
> **Would the tests fail if the feature broke?** Mostly yes. They assert the saved angle, the picture file, mirroring, the night road, bounce without tilt, and the two-picture turn. The gaps are in finding 3. I judged this by reading and did not break the code to try it.
>
> ## How I checked
> - **Ran:** `flutter test test/car_turn_test.dart`, 24 of 24 passed. It prints harmless "would not hit test" warnings for some drags. I also ran `flutter analyze` on `lib/widgets` and `lib/services/settings.dart` (no issues), and a script that read the picture sizes.
> - **Looked at:** all four new pictures. They are clean cut-outs on the 1200 × 474 canvas, about 164 KB in total, with tyres on a matching ground line. I also viewed four existing screenshots: turning, front in Settings, front by day, left by night.
> - **Read only:** everything else. I did not run the full suite; the 157 passes are from the progress file. Nothing was checked on a device.
>
> ## Declined to judge
> - **Swipe distance:** about 70 px after the finger is recognised, with no allowance for a short fast flick. The spec leaves this to the builder.
> - **One side per swipe, and the perspective sign:** both are recorded rulings.
> - **Arrows below the car instead of beside it:** the spec leaves exact styling open.
> - **Rights to the source renders:** `art/CREDITS.md` names the files but not where they came from or their licence. The spec forbids pictures the app has no right to use, so the owner should confirm this.
> - **Smoothness on the real head unit:** this needs a device.

Agent ID: `a1bca365645b6cb27`
