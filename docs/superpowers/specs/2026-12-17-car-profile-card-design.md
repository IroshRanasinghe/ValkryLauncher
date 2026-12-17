# Car profile card: design

Status: approved 2026-12-17

## Why

Settings > Car opens on five full-width rows with a large empty gap and four
identical "Change" buttons, and the car picture is far down the page. The page
should feel like the driver's own car, and be easy to tap in a car.

Mockup: https://claude.ai/artifact/1ovwaUXBLwvaqrYj5MDJN4 (artboard A)

## Approaches

- **A. Profile card (picked by the user, 2026-12-17).** Car and plate on the
  left, four tiles on the right. Most work, but reuses the car picture.
- **B. Tiles only.** Quicker, but plainer; the picture stays down the page.
- **C. Tidier list.** Smallest change, but the wide gap stays.

## What changes

The "Your car" group becomes one card.

**Left: the car**
- The car's name ("Toyota Aqua"), or "Your car" when brand and model are empty.
- The picture the driver chose: own photo, or built-in car in its paint.
- The built-in car still turns by swiping. The two arrows and the side's name
  move up beside the car's name, to save height. An own photo has no arrows.
- The number plate, drawn as a plate. Tap to edit. Empty: "Add number plate".
- "Change picture" scrolls to the "Car picture" group. With no picture yet, an
  outline car icon shows and the button says "Add picture".

**Right: four tiles** (Brand, Model, Year, Engine size)
- Icon, label and arrow on top, value in large type below. The whole tile taps.
- Empty: "+ Not set". Long values shrink to one line, then cut with "…".

**Editing**
- Brand: the existing list, with "Other…".
- Model and number plate: the existing text box.
- Year: a grid from this year back to 1980, opened at the saved year. One tap
  saves. "Other…" opens the text box.
- Engine size: 660, 1000, 1200, 1300, 1500, 1800, 2000, 2500 and 3000 cc, and
  "Other…" for anything else. A value typed earlier, such as "1500CC", is kept
  as typed and shown as the selected choice.
- Saving an empty text box still clears a value.

**Car picture group**
- The preview moves to the card; photo, flip, remove and paint options stay.

**Narrow screens:** below 720 px of page width the car sits above the tiles.

## Not changing

Saved settings and their keys, the "You" and "Welcome screen" groups, other
settings pages, and the home and welcome screens.

## Must not happen

- Losing the ability to turn the car, which is only possible on this page.
- Losing or rewriting details the driver already saved.
- Touch targets under 48 px, or text cut off at large font sizes.

## Left to the builder

- New file `lib/screens/car_profile_card.dart`; `settings_screen.dart` only
  places it.
- `CarTurner` gets a compact form for the card; colours come from the theme, so
  light mode and other accents work.

## Checks

Widget tests for each tile's edit, empty values, the year and engine choices,
turning the car, own photo, and the narrow layout. Golden pictures in wide and
narrow, dark and light. Existing tests in `car_turn_test.dart` and others that
open the Car page are updated where the layout moved.
