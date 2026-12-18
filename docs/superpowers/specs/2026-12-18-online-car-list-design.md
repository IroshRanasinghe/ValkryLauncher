# Online car list: design

Status: online list on hold. Optional car and car in the licence file: asked
for and built 2026-12-18. Chosen instead of the online list and of a Firebase
seller portal (2026-12-18): the car pictures go inside the app. See "Chosen:
pictures inside the app" below.

## Chosen: pictures inside the app

The seller can't pay for Firebase Storage (Blaze plan) and asked for the
simplest way: every car's pictures are bundled. About 0.1 MB a car, so 20 cars
add about 2.5 MB. No internet, no server, less to go wrong.

- `builtInCars` in `lib/services/car_list.dart` is the one list. Plain Dart,
  read by the app and `tool/licence_key.dart`. It replaces `cars.json`.
- A car needs only a grey side photo (`grey.webp`), a paint mask
  (`paint_mask.webp`) and its two wheels measured. Paints come from one list of
  paint colours (`paintColours` in `car_view.dart`); each car names the ones it
  came in, with the maker's names.
- Extras only the Aqua has so far, each optional per car: front and rear photos
  (`endPaints`), 360° turning (`turnPaints`), cut-out rims (`rims`) and lit
  lamps (`lamps`). Without rims a round piece of the photo turns, as on an own
  photo. Without lamps the headlight step shows the dashboard low-beam sign.
- Settings: `carId` says which car (none means the Aqua, so old settings keep
  working); `carPhoto` stays the paint name.
- Setup and Settings → Car list every built-in car as a choice, then its paints.
  "Use my own photo" stays for cars that aren't in the app.
- `tool/new_car.py` prepares a car from one photo: crops it, makes it grey at
  the Aqua's brightness, guesses the wheels, and makes the mask and a preview.
  Windows, lamps and trim are outlined by hand in `tool/cars/<id>.json`.
- Trade-off: each new car needs a new app version, and a licence file can name
  only a car the buyer's version has.
- Still needed for each car: one clear side photo the seller may legally use.

## Built first: the car in the licence file

- Adding a car is optional: last in setup, not counted, and setup finishes
  without it. No Aqua is shown to anyone who didn't choose one.
- The seller is told the car at the sale and adds it when making the key:
  `dart run tool/licence_key.dart 7KQ2-M9XT "Toyota Aqua 2012 white"`. The file
  then has `Car`, `Year` and `Paint` lines under the key.
- Opening (or pasting) it unlocks the launcher and shows the car. It never
  replaces a car the driver already has. Keys without a car work as before.
- `assets/cars/cars.json` is the one vehicle list, read by the tool and the app.
  The online list below will serve the same file, and the same ids.
- No backend: one seller. Customer details stay in `~/car_launcher_keys/sold`,
  never in the public repo.
- Launcher 1.0.5 and older refuse a file with a car in it.

## Why

The app has one built-in car, the Toyota Aqua. Buyers with other cars should
see their own model without the seller making an app for each buyer, and
without the app growing by every car's pictures.

Success: a Vitz owner taps Toyota, Vitz, their years, and sees a Vitz in their
colour on the home screen. A new car reaches every buyer without an app update.

## Not in this version

- Front, rear and 360° pictures of online cars: side view only, left or right.
- General pictures by body type (hatchback, sedan…). Separate, later.
- Removing a photo's background. "Use my own photo" stays as it is now.
- Any change for drivers who use the Aqua or their own photo.

## Approaches

- **A. Online list (picked by the user, 2026-12-18).** Small app, cars added at
  any time. Needs internet once per car.
- **B. Every car inside the app.** Works offline, but each new car needs an app
  update, and the app grows with every car.
- **C. Own photo only.** Already built and covers any car, but the buyer has to
  find and cut out a picture, and gets no paints or lamps.

Where the files live (our call): the public GitHub repo that already serves app
updates. No new account or cost. Firebase or the website could replace it later
by changing one address in a new version.

## What the buyer sees

In setup and in Settings > Car > Car picture, "Choose your car" opens a page:

    Brand    Toyota | Honda | Suzuki
    Model    Aqua | Vitz | Prius | Axio
    Years    2005–2010 | 2010–2019      (skipped when there is only one)

- Picking a car downloads it with a progress bar, then shows it with the paint
  choices. Brand and model are filled in on the car profile if they are empty.
- The model step shows a small picture of each car, downloaded with the list.
- No car is shown until the buyer picks one (asked by the user, 2026-12-18):
  an empty car outline and "No car chosen yet". The Aqua is one car in the list
  like any other, in alphabetical order; it only needs no download.
- The headlight step of setup shows a silver Aqua to anyone without one. It
  shows the buyer's own car instead, or a plain lamp drawing with none.
- The "Your Aqua" label on the home screen becomes the name of the chosen car.
- The last row of each step is "My car isn't here", which opens the own photo.
- No internet: the Aqua, cars already downloaded and "Use my own photo" still
  work. A message says the list needs internet, with "Try again".
- A download that fails keeps the car shown before, with "Try again".

## Files online

One fixed GitHub release with the tag `cars`, marked **pre-release**. App
updates are read from `releases/latest`; a normal release for cars would become
"latest" and break updates for every buyer.

`cars.json` lists the cars:

    {"format": 1, "cars": [{
      "id": "toyota_vitz_2010", "version": 1,
      "brand": "Toyota", "model": "Vitz", "years": "2010–2019",
      "photo": {"file": "toyota_vitz_2010-1-photo.webp", "sha256": "…", "bytes": 72000},
      "mask":  {"file": "toyota_vitz_2010-1-mask.webp",  "sha256": "…", "bytes": 12000},
      "thumb": {"file": "toyota_vitz_2010-1-thumb.webp", "sha256": "…", "bytes": 6000},
      "wheels": [[x, y, radius], [x, y, radius]],
      "lamps": {"head": [[x, y]…], "tail": [[x, y]…]}
    }]}

- Pictures are 1200 × 474 like the Aqua: grey car facing right, no background.
  The mask is white where the body is painted. Measurements are photo pixels.
- File names carry the version, so a corrected picture is a new file.
- A car the app can't read (missing field, bad measurement) is left out; the
  rest of the list still shows. A newer `format` asks the buyer to update.

## In the app

- **Car model:** what is now fixed for the Aqua (pictures, wheels, lamps,
  paints) becomes data of one car. The Aqua is the first; it keeps its rim and
  brake pictures, front and rear, and 360° turning.
- **Online cars** turn their wheels the way own photos do, from two circles, so
  no separate wheel pictures are needed.
- **Paints:** the existing paint curves recolour any grey photo. Online cars use
  plain names (Blue, Red), since the Aqua's names are Toyota's own.
- **Saved choice:** new setting `carId`; none means no car chosen. Existing
  buyers who picked an Aqua paint are given the Aqua's id once, so nothing
  changes for them. Not `carModel`: start-up deletes that old key. `carPhoto`
  keeps the paint.
- **Storage:** the app's own folder, one folder per car. Only the chosen car is
  kept. Files are saved under a temporary name and moved once all have passed.
- **Checks:** https only, plain file names only, size at most 2 MB each, and the
  sha256 must match before a picture is used.
- **Corrections:** when the list is opened, a newer version of the chosen car is
  downloaded. Nothing is checked while driving.
- **Backup:** `carId` is in the settings backup, the pictures are not. After a
  restore the car downloads again; until then the outline car shows.
- The address is built in from `tool/release.conf` (`CARS_URL`), like updates.

## Seller's tool

`tool/add_car.py` takes a grey photo, its mask and the measurements, checks the
size and transparency, names the files, works out the sha256 and updates
`cars.json` in `release/cars/`. The seller uploads that folder to the `cars`
release.

## Pictures

Each car needs one picture the seller may distribute in a paid app: their own
photo, or a render from a 3D model whose licence allows it. The mask and
measurements are made from it. This is the only part that blocks a new car.

First cars suggested: Aqua (built in), Vitz, Wagon R, Fit, Alto, Prius, Axio,
Vezel, Premio, Swift. To be confirmed by what customers drive.

## Order of work

1. Turn the Aqua into data of one car. Screens look the same as before.
2. Read `cars.json`, download, check and keep a car.
3. The "Choose your car" page, in setup and Settings.
4. `tool/add_car.py`, and a test car made from the Aqua to try the download.
5. The Vitz, on a real car player. Needs its picture.
6. The other cars, without an app update.

Steps 1 to 4 can be finished without any new picture.

## Testing

- Aqua: every existing test passes and its screenshots look the same.
- List: good, broken entry, newer format, no internet.
- Download: good, interrupted, wrong sha256, too big, bad file name.
- Choosing: one or several year ranges, failed download keeps the old car,
  restart keeps the choice, restore downloads it again.
- The page at 1024×600, 800×480 and 1280×480.
