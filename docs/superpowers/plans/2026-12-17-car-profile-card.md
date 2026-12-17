# Car profile card: implementation plan

> **For agentic workers:** use superpowers:executing-plans. The user asked to
> start at once, so this is built natively in one session. Nothing is committed
> until the user asks (the branch holds other unfinished work).

**Goal:** replace the "Your car" rows in Settings > Car with one profile card.

**Architecture:** a new `CarProfileCard` reads and writes `AppSettings`.
`CarTurner` gains a compact heading form. `_CarPage` places the card and
scrolls to the picture options.

**Tech Stack:** Flutter, flutter_test.

**Spec:** `docs/superpowers/specs/2026-12-17-car-profile-card-design.md`

## Global constraints

- Saved keys and values are never rewritten unless the driver picks a new one.
- Touch targets at least 48 px. Colours come from the theme and `accent`.
- Car above tiles below 720 px of page width.

## Review focus

- A long brand or model: one line, no overflow.
- Large system text: no overflow.
- A portrait own photo: stays inside the car area.
- "1500CC" saved earlier: shown as selected, not rewritten.
- Cancelling "Other…": keeps the old value.

## Task 1: compact `CarTurner`

Files: `lib/widgets/car_turner.dart`, `test/car_profile_card_test.dart`

- [ ] Test: with `heading`, the arrows sit above the car and still turn it.
- [ ] Add `final Widget? heading` to `CarTurner`. When set: heading, arrows and
  side name in one row above the car; no dots and no help text.

## Task 2: `CarProfileCard`

Files: create `lib/screens/car_profile_card.dart`; modify
`lib/screens/settings_screen.dart` (`_askText` -> `askText`,
`SettingsPills._choose` -> `choose`); test as above.

Produces: `CarProfileCard({required VoidCallback onChangePicture})`.

- [ ] Tests: each tile edits its setting; empty values; year grid opens at the
  saved year; engine choices; Review focus cases; own photo; narrow layout.
- [ ] Build the card and the choice grid dialog.

## Task 3: place it on the page

- [ ] Test: "Change picture" brings the picture options into view.
- [ ] `_CarPage` becomes stateful, uses the card, and drops the old preview.
- [ ] Update `car_turn_test.dart` where the layout moved; take new pictures in
  wide, narrow, dark and light; run the whole test suite and `flutter analyze`.
