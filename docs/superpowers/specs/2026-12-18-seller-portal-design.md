# Seller portal with Firebase: design

Status: not chosen (2026-12-18). The seller chose pictures inside the app
instead; see the online car list design. Kept as an idea for later.

## Why

The seller knows each buyer's car at the sale and wants the app to arrive set
up. The licence file does this for the Aqua only, and the buyer has to open a
file. With a portal, the seller types the unit code once and the buyer's app
unlocks and shows the car by itself.

Success: seller saves a Vitz owner's code and photo on a phone. Within a minute
of going online, that unit is licensed and shows the Vitz, and keeps doing so
without internet.

## Not in this version

- Online payment, more than one seller, buyers logging in.
- Taking a licence back, or any check that can lock a licensed unit.
- Removing backgrounds: done on remove.bg first.
- Front, rear and 360° pictures. Uploaded cars show from the side.

## Approaches

- **A. Firebase and a portal (picked by the user, 2026-12-18).** Easiest for
  seller and buyer on every sale. Most work; units need internet once.
- **B. The photo inside the licence file.** Small, works offline, no accounts.
  The buyer opens a file and the seller uses a command on a computer.
- **C. A car list on GitHub.** Free, but no customer records and no way to set
  up one buyer's unit.

B's file stays as the way for units without internet (already built, Aqua only;
the portal can also save a file with the photo in it, later).

## How a sale goes

1. The buyer installs the app and sends the unit code and a side photo, or says
   which car.
2. In the portal the seller enters code, car, year and colour; picks a car
   already in the portal or uploads the photo; and marks the two wheels.
3. Save. The portal makes the licence key and stores it with the car.
4. The buyer's app finds its code, saves the key and picture, and shows the car.

## The portal

A web page on Firebase Hosting that works on a phone. Three pages:

- **Buyers:** search, and each buyer's car and whether their unit has been set
  up by the portal. Add or edit: code, name, phone, car, year, colour, photo, note.
- **Cars:** pictures used again for the next buyer of the same model. The Aqua
  is there from the start.
- **Settings:** load the licence key file, download a backup, sign out.

Only the seller's Google account can sign in to it.

**The private licence key never goes to Firebase.** The seller opens
`licence_private.json` from their own device. The portal makes keys in the
browser and forgets it when the page closes. Without it buyers can be edited,
but no new key made.

## Data in Firestore

| Where | What | Who can read |
|---|---|---|
| `units/{unitCode}` | licence key, car, year, paint, wheels, version | anyone who knows the code |
| `unitPhotos/{unitCode}` | that buyer's own photo | anyone who knows the code |
| `carPhotos/{carId}` | pictures used for many buyers | anyone with the car's id |
| `customers/{unitCode}` | name, phone, note | the seller only |

- Nobody but the seller can list or write anything. A key fits one unit only, so
  reading another unit's document is of no use.
- The photo must not show the number plate: the portal reminds the seller to
  cover it.
- Photos are made smaller in the browser: 1200 px wide WebP, at most 700 KB,
  usually about 0.1 MB. They fit in the database, so Cloud Storage, which needs
  the paid plan, isn't used.

## In the app

- Reads Firestore over plain https, with no Firebase or Google Play packages:
  some car players don't have Play services.
- **When it looks:** without a licence, when the licence screen opens, at each
  car start and every 10 minutes. With one, once a day, for a changed car.
- The key is checked as today, with the built-in public key. A fake or wrong key
  from the internet does nothing.
- The picture is stored on the unit and shown as an own photo, so its wheels
  turn. A car with a built-in picture (the Aqua) downloads nothing.
- **The buyer's choice wins:** a car the buyer picked is never replaced. A later
  change in the portal only replaces a car that came from the portal.
- No internet or Firebase down: nothing changes, licensed units carry on, and
  the licence file still works.
- The licence screen says "This can take a minute after you've paid", with
  "Check now". The trial is as before.

## Cost and limits

Firebase's free plan: 50,000 reads and 20,000 writes a day, 1 GiB stored and
10 GiB sent a month. One unit reads a few documents a day. 1 GiB holds roughly
10,000 photos. Above the limits requests fail until the quota resets; units that
are already set up don't notice.

## Privacy

The app sends only its unit code, and only to Firebase. Buyers' names and phone
numbers are personal data: seller-only, deletable from the portal, and mentioned
to the buyer at the sale.

## Order of work

1. **Firebase project** (the seller creates it and signs in), database and
   access rules, with tests that strangers can't list, write or read customers.
2. **Portal:** sign-in, Buyers, Cars, wheel marking, key making.
3. **App:** look up, check, save, show.
4. **Test** on a real car player: online, offline, wrong code, changed car.
5. **Move over:** add buyers already sold to, from `~/car_launcher_keys/sold`.
6. Release. Until then the licence file is the way to sell.

## Testing

- Rules: every read and write above, as the seller, a stranger and nobody.
- Keys made in the browser are the same as the ones from `tool/licence_key.dart`.
- App: new unit, licensed unit, buyer's own car, bad key, cut-off photo, no
  internet, Firebase full.
- Portal at phone and computer width.

## Needed from the seller

- A Google account for Firebase and the portal.
- A photo of one car that isn't an Aqua, for the first test.
