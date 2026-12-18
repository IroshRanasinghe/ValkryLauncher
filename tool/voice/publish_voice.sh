#!/usr/bin/env bash
# Publishes the welcome voice downloads as the GitHub release "voice".
#
#   tool/voice/publish_voice.sh            # pack and upload
#   tool/voice/publish_voice.sh --dry-run  # only pack, into build/voice/
#
# Packs tool/voice/clips/<speaker>/ into voice-<speaker>.zip and writes
# voice.json (a new version number, and each zip's size and SHA-256). The
# launcher reads voice.json from
#   https://github.com/<repo>/releases/download/voice/voice.json
# and downloads the chosen voice when it is newer than the one it has.
#
# The release is a pre-release, so it never becomes "latest": app updates
# keep coming from the newest version release (tool/release.sh).
set -euo pipefail

cd "$(dirname "$0")/../.."
REPO=$(sed -n 's|^UPDATE_URL=https://github.com/\([^/]*/[^/]*\)/.*|\1|p' tool/release.conf)
[ -n "$REPO" ] || { echo "No GitHub repository in tool/release.conf (UPDATE_URL)"; exit 1; }
TAG=voice
OUT=build/voice
rm -rf "$OUT"
mkdir -p "$OUT"

VERSION=$(date -u +%Y%m%d%H%M)
packs=""
for dir in tool/voice/clips/*/; do
  speaker=$(basename "$dir")
  zip_file="voice-$speaker.zip"
  # Stored (-0): the clips are already compressed. -X: no extra file data.
  (cd "$dir" && zip -q -0 -X "../../../../$OUT/$zip_file" ./*.ogg lengths.json)
  bytes=$(stat -f%z "$OUT/$zip_file" 2>/dev/null || stat -c%s "$OUT/$zip_file")
  sum=$(shasum -a 256 "$OUT/$zip_file" | cut -d' ' -f1)
  [ -n "$packs" ] && packs="$packs,"
  packs="$packs
    \"$speaker\": {\"file\": \"$zip_file\", \"bytes\": $bytes, \"sha256\": \"$sum\"}"
  echo "$speaker: $bytes bytes"
done

cat > "$OUT/voice.json" <<EOF
{
  "version": $VERSION,
  "packs": {$packs
  }
}
EOF
echo "Version $VERSION in $OUT/"

if [ "${1:-}" = "--dry-run" ]; then exit 0; fi

if ! gh release view "$TAG" -R "$REPO" >/dev/null 2>&1; then
  gh release create "$TAG" -R "$REPO" --prerelease --latest=false \
    --title "Welcome voice" \
    --notes "Voice recordings the launcher downloads for its welcome. Not an app release."
fi
# The zips first: voice.json, which points at them, goes last.
gh release upload "$TAG" -R "$REPO" --clobber "$OUT"/voice-*.zip
gh release upload "$TAG" -R "$REPO" --clobber "$OUT/voice.json"
echo "Published https://github.com/$REPO/releases/tag/$TAG"
