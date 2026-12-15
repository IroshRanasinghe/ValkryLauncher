# Car Launcher — agent log

## Session 1 — 2026-12-04 — Research the reference launcher (drivelauncher.lk)

**You (dispatching `web-fetch`):**

> Fetch https://www.drivelauncher.lk/ (and any obvious feature/product subpages linked from it). Summarize in detail: what the product is (it appears to be an Android launcher, likely for car head units / Android players), its full feature list, UI layout description (home screen widgets, dock, app drawer, music/nav widgets, speedometer, clock, weather etc.), color scheme / visual style, screen orientation (landscape?), any screenshots' descriptions, pricing/target devices. Be concrete — I will use this to build a similar Flutter app.

**`web-fetch`:**

> Drive Launcher research report. Pages read: homepage (partly truncated), /get-app, /buy (first ~40k of 250k chars, rest summarised), /user-guide (first ~40k of 100k chars, rest summarised). Screenshots only available as alt text.
>
> **What it is:** A home-screen replacement launcher for Android car head units ("car players"). Tagline: "Your car. On your screen." Shows your car's picture in your model and colour, plus speed, music, navigation and weather. Vendor: Teach Me It (Pvt) Ltd, Sri Lanka. Version 4.48.22.4, distributed as an APK. Some features may not work on players with a built-in 360° camera.
>
> **Pricing & licensing:** Rs 999 (from Rs 1,499), one-time. Key format DL-XXXX-XXXX-XXXX, emailed instantly, internet needed once to activate, one licence per car player. Payment via PayHere. "Trusted by 450+ drivers". Custom exact car Rs 2,500 (4 photos, up to 5 working days).
>
> **Target devices:** Android 5+, any Android car player, 2 GB RAM, 9″/10″ head units, offline after activation.
>
> **Features:** Four layouts: Classic, Dashboard, Calm, Horizon (the last three are landscape only). Three styles: Classic, Sport, Skyline. Theme: Auto (dark with headlights or after sunset), Follow car, Day, Night. Headlight detection lights up the on-screen car. Car catalogue of ~150 models with paint colours (long-press the car to change colour) or your own side-view PNG. Dock buttons: tap to open, long-press to assign an app, "Use default". Apps drawer with search; long-press opens Android app info. Now playing card (title, artist, art, prev/play/next) via notification access. Next-turn card from Google Maps, Waze, HERE and Sygic. Speed card with trip, drive time and heading. Speed alert, Off or 50–120 km/h, with a chime. Weather card. "Where to?" with Home, Work, Fuel and Parking. Car start options: resume music, open navigation, play radio. Trip resets at each car start. Auto-update button.
>
> **Layouts:** Classic has a home icon top-left, clock and Auto/Day/Night top-right, speed, now-playing and weather cards, the car in the centre, and a dock of Navigation, Music, Video, Phone, Radio, Connectivity, Settings and Apps. Dashboard is infotainment style with a status bar, Where to?, next turn, a large music card, speed/trip/weather and the lit car. Calm is minimal: a big speed number with a road-sign limit, an orange next-turn card and one music bar. Horizon has a glass speedometer over an open road, a blue glow at night, and red above the limit.
>
> **Visual style:** Dark, glare-free night theme and a bright studio day theme. Orange accents for next turn and the update button, red for speed alerts and Sport, blue glow in Horizon. Rounded, translucent glass cards. Landscape is the primary target.
>
> **Limits:** The #features section was missing; the ends of the buy and guide pages were only summarised; screenshots were not viewed; several subpages (/cars, /radio, /faq, …) were not read.
>
> *(agent ID: a2fcb5a8a7f2d3045)*

## Session 2 — 2026-12-04 — Find free-licence real Toyota Aqua side photos

**You (dispatching `web-fetch`):**

> I need free-licence (CC BY, CC BY-SA, CC0 or public domain) photos of a Toyota Aqua (1st gen NHP10, 2011-2021; also called Prius c) taken from a pure SIDE profile (car parallel to camera, ideally facing right, full car visible, uncluttered background). Look on Wikimedia Commons: fetch https://commons.wikimedia.org/wiki/Category:Toyota_Aqua and its subcategories (e.g. Category:Toyota_Aqua_(NHP10), Category:Toyota Prius c, and any "side view" subcategory). Also try https://commons.wikimedia.org/w/index.php?search=Toyota+Aqua+side&title=Special:MediaSearch&type=image .
>
> For the best 3-6 candidates, open each File: page and report: exact File: page URL, direct original image URL (upload.wikimedia.org), pixel dimensions, file size, licence, author (for attribution), body colour, which way the car faces, and whether it is a true side profile (vs 3/4 view). Rank them by how suitable they are for cutting out as a clean side-view car image. Only report what you actually saw on the pages.

**`web-fetch`:**

> Wikimedia Commons search for free-licence pure side-view Toyota Aqua (NHP10) photos. Caveat: WebFetch gave me page text and metadata, not a view of the pictures, so colour, facing and angle come from category tags or file names and need a visual check. No right-facing candidate was found; the best ones face left.
>
> 1. **File:Toyota AQUA S (NHP10) left.JPG.** https://commons.wikimedia.org/wiki/File:Toyota_AQUA_S_(NHP10)_left.JPG. 2,498×1,834, 2.25 MB, CC0 1.0, by Tokumeigakarinoaoshima (2015). Blue per category, facing left.
> 2. **File:Black Toyota AQUA X-URBAN (NHP10) left.JPG.** 2,384×1,656, 1.05 MB, CC0 1.0, same author. Black, facing left.
> 3. **File:Toyota Aqua X (side).jpg.** 3,485×2,200, 4.12 MB, CC BY 2.0, by Masahiko OHKUBO (Flickr mah_japan). White, 2021 model; facing not stated.
> 4. **File:Toyota DAA-NHP10 Aqua (22100309084).jpg.** 3,471×2,314, 1.23 MB, CC0, by 先従隗始. White with TRD parts; likely a 3/4 view.
> 5. **File:Toyota Aqua (52222622083).jpg.** The uncropped original of #3. 4,000×3,000, 7.45 MB, CC BY 2.0.
>
> Category:Toyota Aqua has no "side view" subcategory. Category:Toyota Aqua (NHP10) has 124 files, and not all were checked. Recommended next step: visually check #1 and #2, flip if needed, and keep the CC BY attribution for #3 and #5.
>
> *(agent ID: a7679c4456179be11)*

**Outcome:** The user approved downloading #1 and #2. On a visual check, both are rear three-quarter views, and #3 is a front three-quarter view. #1 (dark blue, CC0) was used: cut out with macOS Vision, cleaned, and shipped as `assets/cars/aqua/aqua.png`. Credits are in `art/CREDITS.md`.
