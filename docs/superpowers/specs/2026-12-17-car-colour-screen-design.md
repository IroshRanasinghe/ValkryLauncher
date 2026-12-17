# Car colour screen: design

Status: approved 2026-12-17

## Why

The paint dots sit at the bottom of Settings > Car and the car is now at the
top, so the driver can't see the car change. The dots show no names either.

Mockup: https://claude.ai/artifact/1ovwaUXBLwvaqrYj5MDJN4 ("Colour 1")

## Approaches

- **1. Colour screen (picked by the user).** Big live car beside named
  colours. One extra tap to open.
- **2. Small cars.** Easy to compare, but small, and fills the page.
- **3. Dots under the car.** No extra screen, but small targets and no names.

## What changes

- The car card gets a "Colour" button with a dot in the current paint. "Change
  picture" becomes "Picture" so plate, colour and picture fit on one line.
- It opens a full screen: the car on the left (always from its right side, the
  view that shows most paint), all 11 paints with names on the right. Narrow
  screens put the car on top.
- One tap changes and saves the paint. Back and "Done" both close the screen.
- The old dots go. First-time setup uses the same named colours.

## Not changing

The paints, saved keys, the side chosen for the home screen, and the accent
following the car. With an own photo or no picture the button is hidden,
because the app can't repaint a photo.

## Checks

Tests for opening, picking, the hidden button, the kept side, large text and
narrow screens, and setup; pictures in dark, light and narrow.
