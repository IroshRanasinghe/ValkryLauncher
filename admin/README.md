# Admin website

Changes the launcher's layouts, look and other settings from a browser. Cars
pick changes up by themselves.

## How it works

- The website writes to a Firebase Realtime Database. Each car keeps a
  connection open to it and gets changes within seconds. A car without internet
  gets them when it's next online.
- Nothing changes on a car's screen until it has stood still for 2 minutes.
- Each setting is either left to the driver, **sent once** (the driver can
  change it afterwards), or **locked**. When a lock is taken away, the driver's
  own choice comes back.
- "All cars" reaches every unit running a build that knows the database.
  "Single cars" are ones you add by unit code; their own settings win.

## Set it up once

1. In the [Firebase console](https://console.firebase.google.com) create a
   project, then add: a **Realtime Database** (locked mode), **Authentication**
   with the Email/Password method, and a **Web app** with Firebase Hosting.
   In Authentication, Settings, User actions, switch off "Enable create
   (sign-up)".
2. Put the rules and the website online:

       cd admin
       firebase deploy --project <project-id>

3. Make yourself an administrator. In Authentication, add a user with your
   email. Open the website and sign in: it shows your ID. In the database, add
   `admins` → `<your ID>` → `true` (a boolean, not text), then press "Try again".
4. Put the database's address in `REMOTE_CONFIG_URL` in `tool/release.conf` and
   release a new version. Cars follow the website once they have that version.

## Try it on this computer

`npm start` runs everything locally, without a Firebase project. Open
http://127.0.0.1:5005. Create a user and its `admins` entry in the emulators
first (add `"ui": { "enabled": true }` in firebase.json for pages to do that).

To connect a launcher on an Android emulator:

    flutter run --dart-define=REMOTE_CONFIG_URL='http://10.0.2.2:9000?ns=demo-valkry-default-rtdb'

`npm test` checks the website's logic and the database rules.

## Add a setting

Add it to `lib/services/remote_catalog.dart`, then run
`UPDATE_CATALOG=1 flutter test test/remote_catalog_test.dart`, which rewrites
`public/catalog.json`. Never add anything private: anyone who knows the
database address can read the settings for all cars.

## What cars report

Only cars you've added: launcher version, layout in use, which settings they
have, and when they were last online. No location, trips or names.
