# display-sizes — agent log

Fixing the portrait-size widget test failures in `test/display_sizes_test.dart` on branch `fix/display-sizes`. These were found during report-1008 (see [../report-1008/report-1008_agent_log.md](../report-1008/report-1008_agent_log.md)).

## Session 1 — 2026-12-19 — fix the 4 failing display_sizes tests

**You (user):**

> have the agents fix the display sizes test failures

**You (dispatching `general-purpose` — "Fix display_sizes_test failures", worktree):**

> You are fixing failing widget tests in a Flutter car launcher app (Dart in lib/, tests in test/). The project uses flutter_bloc with data/domain/presentation layering — respect it.
>
> ## Setup first
> Your worktree may start on the wrong base (previous agents' worktrees started on `main`, which only has a README). Before anything else run `git log --oneline -1`; if HEAD is not 2e9ed01, run `git reset --hard 2e9ed01` (that is the tip of branch `fix/display-sizes`, which is what you must work on). If your worktree lacks `android/gradlew` you don't need it — this is Dart-only work.
>
> ## The failures
> On `fix/display-sizes` @ 2e9ed01, `flutter test` gives +1070 −4. All 4 failures are in `test/display_sizes_test.dart`:
> - "trips fits 600x1024"
> - "trips fits 720x1280"
> - "music fits 600x1024"
> - "radio fits 600x1024"
> Each fails with: "Looking up a deactivated widget's ancestor is unsafe". They also failed before the two most recent commits (which only touched Kotlin channel arg parsing and lib/services/route_path.dart), so they come from the display-size / portrait-layout work on this branch — e.g. 530fb6b "feat: home screen for portrait head units" and 222185d "fix: every home layout looks the same on every screen size". 600x1024 and 720x1280 are portrait sizes; the landscape sizes pass.
>
> ## What to do
> 1. Use systematic debugging. Run the 4 tests alone (`flutter test test/display_sizes_test.dart --plain-name "..."`) and read the full stack: find which widget calls `context.findAncestor…`/`Theme.of`/`MediaQuery.of`/`Navigator.of`/`ScaffoldMessenger.of`/`context.read` etc. on a context that has been deactivated (typically: using a `BuildContext` after an `await`, in a timer/stream/listener callback, in `dispose()`, or a layout switch at portrait sizes that unmounts a subtree while a callback still holds its context). Use `git log -p` on the recent display-size commits to see what changed.
> 2. Decide whether it is a real production bug (most likely — the same thing would crash on a portrait head unit) or a test-harness artefact. Fix the root cause in production code if it is a real bug (e.g. capture the dependency before the async gap, check `mounted`, cancel the subscription in `dispose`, avoid looking up ancestors in `dispose`). Do NOT weaken, skip, or delete the tests, and do not just wrap in try/catch.
> 3. Run the whole `flutter test` suite and `flutter analyze` — everything must pass, 0 failures.
> 4. Commit in your worktree with a clear message ending with the line:
> Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
> Do NOT push. Do not touch unrelated code. Do not run `./gradlew assembleRelease`.
>
> ## Return
> - Root cause (file:line, which ancestor lookup, on what deactivated context, and why only at portrait sizes / only for trips, music and radio)
> - Whether it's a production bug a real portrait head unit would hit
> - Every file/line changed and why
> - Actual output of the full `flutter test` and `flutter analyze` runs
> - Branch name and commit hash
> - Anything you could not confirm

**`general-purpose`:**

> ## Result
> All 4 display-size failures are fixed. The full suite passes (+1074, 0 failures) and `flutter analyze` reports no issues. The fix is committed as **75491c1** on branch `worktree-agent-a6c7f1036d77d0d0c`, on top of 2e9ed01 (the tip of `fix/display-sizes`). Nothing was pushed. Before starting, HEAD was 9d5a04b (main), so I reset it to 2e9ed01.
>
> ## Root cause: a layout overflow, not a deactivated-context bug
> The "Looking up a deactivated widget's ancestor is unsafe" message is a secondary error. It was raised inside `widget_inspector.dart` (`_describeRelevantUserCode`, called from `FlutterError.dumpErrorToConsole`) while the test reporter tried to describe the real error after the tree had been torn down. No app code appears in that stack. The real error, printed first in each run, is **"A RenderFlex overflowed … on the right"**: a horizontal Row, 48dp tall (the height of the close IconButton), that is wider than the space it gets.
> - **trips 600x1024:** overflow 154dp at width 552 (600 minus 2×24 padding).
> - **trips 720x1280:** overflow 34dp at width 672.
> - **music 600x1024:** overflow 84dp.
> - **radio 600x1024:** overflow 117dp. The radio title, "Internet radio", is longer than "Music files".
>
> The overflowing Rows are the screen headers:
> - **`lib/screens/trips_screen.dart` ~line 40 (at 2e9ed01):** `Row[Text('Trips & fuel'), SizedBox(24), SegmentedButton(4 segments, fixed width), Spacer, close button]`.
> - **`lib/screens/media_screen.dart` ~line 47:** `Row[Text(title), Spacer, 3 fixed-width ChoiceChips, SizedBox(16), close button]`.
>
> None of the header items can shrink, so at portrait widths the Row is wider than the screen. Landscape sizes are all 800dp wide or more, so they fit. Phone, the other screen with tabs, already wraps its SegmentedButton in `Flexible`, which is why it passes.
>
> These headers weren't changed recently. They have been fixed-width all along, and the failures only appeared when 222185d / 530fb6b added portrait sizes to `display_sizes_test`.
>
> **It is a real production bug.** On a 600- or 720-wide portrait head unit, the header overflows and the close button is pushed partly or fully off screen. In release builds that just means clipped content rather than a crash.
>
> ## Changes (commit 75491c1, 2 files)
> - **`lib/screens/trips_screen.dart` (`_TripsScreenState.build`):**
>   - The SegmentedButton is now built once into a `tabs` local.
>   - In portrait (`MediaQuery.orientationOf(context) == Orientation.portrait`), the header row is just the title, a Spacer and the close button. `tabs` sits on its own full-width line below it (`SizedBox(width: double.infinity)`).
>   - In landscape, `tabs` sits in `Expanded(Align(centerLeft))`, so it takes only the space between the title and the close button. The close button stays pinned to the right, so wide screens look as before.
> - **`lib/screens/media_screen.dart` (`_MediaScreenState.build`):**
>   - The chips are built into a `chips` list. Their left-padding wrappers were removed; the parent now adds the gaps.
>   - In portrait they go in `Wrap(spacing: 10, runSpacing: 10)` on their own line under the title.
>   - In landscape they stay inline, with `SizedBox(width: 10)` between them.
>   - The title (which repeats the selected chip) is now `Expanded`, with `maxLines: 1` and an ellipsis, replacing the `Spacer`. It is the part that gives way if space runs short.
>
> I rendered the screens to check them, not just the test result. My first attempt (Flexible segments only) stopped the overflow but broke the trips labels mid-word ("Trip/s", "Fue/l") and cut the radio title to "In…", so I replaced it with the own-line layout above. In the final renders, `trips_600x1024`, `radio_600x1024` and `trips_1280x720` / `music_1024x600` all look clean, and the landscape headers look the same as before. The PNGs in `test/goldens/sizes/` are not tracked by git, so nothing changed there.
>
> No test was changed, skipped or weakened, and there is no try/catch. This is UI-only, presentation-layer work, so the Bloc/data/domain layers were not touched.
>
> ## Verification output
> - 4 targeted tests, plus every size of trips, music and radio: 27 of 27 passed.
> - Full `flutter test`:
>   ```
>   06:17 +1074: .../test/display_sizes_test.dart: (tearDownAll)
>   06:17 +1074: All tests passed!
>   ```
> - `flutter analyze`:
>   ```
>   Analyzing agent-a6c7f1036d77d0d0c...
>   No issues found! (ran in 2.2s)
>   ```
>
> ## Not confirmed
> - **Real hardware:** I haven't tried it on a portrait head unit; only the widget-test renders were checked.
> - **768x1024:** this size is also portrait, so trips and media now stack the tabs there too. That is a deliberate consequence of the orientation rule; those headers fitted inline before.
> - **Agent log:** I didn't write the `docs/<task>/…_agent_log.md` that the user's global CLAUDE.md asks for. That is for the dispatching session to do.

Agent ID: a6c7f1036d77d0d0c

---

**Coordinator — verification and merge:** Re-ran on 75491c1: `flutter analyze` gave No issues found, and `flutter test` gave +1074, All tests passed. `fix/display-sizes` was still at 2e9ed01, so 75491c1 was fast-forward merged into it as the user asked. The agent worktree and branch were then removed.
