# Internet radio: station grid

**Why:** the station list (76 for Sri Lanka) takes too much scrolling in the car.

**Goal:** stations as big tiles in pages; no vertical scrolling. Playback, saved
favourites and the steering wheel buttons stay as they are.

**Approaches shown as mockups:** A, big tiles, 10 per page; B, compact tiles,
12 per page; C, favourites always beside a smaller grid. **Picked: A**, the
easiest to see and tap while driving. Its cost: favourites are one tap away.

**Design**
- A row on top: Favourites, country, search. Opens on Favourites when there are
  any, else on the country. Tapping the country when it is already shown opens
  the list of countries. A search shows its results in the country view.
- Below it a page of tiles, 5 x 2 on a 1029 x 480 screen; other screens get as
  many as fit. Change page with the side arrows or a sideways swipe; dots show
  the place (numbers when there are many pages).
- Tile: logo, name, star. Without a logo: coloured initials. The playing
  station has an accent outline.
- The now-playing bar shows the station's logo next to the moving bars.
- The bar hides while the keyboard is open, to leave room.
