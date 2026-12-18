#!/bin/bash
# Builds the release APKs into release/ and writes release/update.json, the
# file the launcher's "Check for updates" reads.
#
#   1. Raise the version in pubspec.yaml, e.g. 1.0.0+1 → 1.0.1+2.
#      The number after + must go up every release.
#   2. tool/release.sh "What's new in this version"
#   3. Upload everything in release/<version>/ to one place, e.g. a new
#      GitHub release. The update link in the launcher is the address of
#      update.json there (for GitHub:
#      https://github.com/<you>/<repo>/releases/latest/download/update.json).
#
# Releases are signed with the key in ~/car_launcher_keys. Back that folder
# up: Android only installs an update signed with the same key as the
# version already on the unit. The update link comes from tool/release.conf.
set -euo pipefail
cd "$(dirname "$0")/.."
FLUTTER="${FLUTTER:-$HOME/develop/flutter/bin/flutter}"
NOTES="${1:-}"

# shellcheck source=release.conf
source tool/release.conf
if [ ! -f "$HOME/car_launcher_keys/key.properties" ]; then
  echo "No release key in ~/car_launcher_keys. Units would refuse this update." >&2
  exit 1
fi
if [ -z "${UPDATE_URL:-}" ]; then
  echo "Note: UPDATE_URL in tool/release.conf is empty, so this build has no"
  echo "built-in update link (customers would have to type one in)."
fi
DEFINE="--dart-define=UPDATE_URL=${UPDATE_URL:-}"
# Licence keys are checked with this public key. Without it the app would
# refuse every key, so there is no release without it. The private key next to
# it must never be built in: anyone could read it there and make keys.
LICENCE="$HOME/car_launcher_keys/licence_public.json"
if [ ! -f "$LICENCE" ]; then
  echo "No licence keys. Run once: dart run tool/licence_key.dart --setup" >&2
  exit 1
fi
if grep -qE 'PRIVATE|SECRET' "$LICENCE" || ! grep -q '"LICENCE_PUBLIC_KEY"' "$LICENCE"; then
  echo "$LICENCE must hold the public key and nothing else." >&2
  exit 1
fi
if [ -z "${LICENCE_CONTACT:-}" ]; then
  echo "Note: LICENCE_CONTACT in tool/release.conf is empty, so the licence"
  echo "screen says \"WhatsApp\" without a number."
fi
LICENCE_DEFINES=("--dart-define-from-file=$LICENCE" "--dart-define=LICENCE_CONTACT=${LICENCE_CONTACT:-}")
if [ -z "${REMOTE_CONFIG_URL:-}" ]; then
  echo "Note: REMOTE_CONFIG_URL in tool/release.conf is empty, so the admin"
  echo "website can't reach this build."
fi
REMOTE_DEFINE="--dart-define=REMOTE_CONFIG_URL=${REMOTE_CONFIG_URL:-}"

VERSION_LINE=$(grep -E '^version:' pubspec.yaml | head -1)
NAME=$(echo "$VERSION_LINE" | sed -E 's/version: *([^+]+)\+([0-9]+).*/\1/')
BUILD=$(echo "$VERSION_LINE" | sed -E 's/version: *([^+]+)\+([0-9]+).*/\2/')
echo "Building Car Launcher $NAME (build $BUILD)"

"$FLUTTER" build apk --release --split-per-abi --obfuscate --split-debug-info=build/debug-info "$DEFINE" "$REMOTE_DEFINE" "${LICENCE_DEFINES[@]}"
OUT="build/app/outputs/flutter-apk"
DEST="release/$NAME"
mkdir -p "$DEST"
cp "$OUT/app-arm64-v8a-release.apk"   "$DEST/car_launcher-$NAME-arm64.apk"
cp "$OUT/app-armeabi-v7a-release.apk" "$DEST/car_launcher-$NAME-arm32.apk"
"$FLUTTER" build apk --release --obfuscate --split-debug-info=build/debug-info "$DEFINE" "$REMOTE_DEFINE" "${LICENCE_DEFINES[@]}"
cp "$OUT/app-release.apk" "$DEST/car_launcher-$NAME-universal.apk"

NOTES="$NOTES" NAME="$NAME" BUILD="$BUILD" python3 - "$DEST/update.json" <<'PY'
import json, os, sys
n = os.environ["NAME"]
json.dump({
    "versionName": n,
    "build": int(os.environ["BUILD"]),
    "notes": os.environ.get("NOTES", ""),
    "apks": {
        "arm64-v8a": f"car_launcher-{n}-arm64.apk",
        "armeabi-v7a": f"car_launcher-{n}-arm32.apk",
        "universal": f"car_launcher-{n}-universal.apk",
    },
}, open(sys.argv[1], "w"), indent=2)
PY
echo
echo "Done. Upload these together:"
ls -la "$DEST"
