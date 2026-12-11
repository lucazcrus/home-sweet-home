#!/bin/bash
# Home update checker. Installed under ~/Library/Application Support/HomeSweetHome/updater.
# Updates the SAME Home.app, never starts an update while Home is running.
set -euo pipefail
APP_PATH="${HOME_APP_PATH:-/Applications/Home.app}"
REPO='lucazcrus/home-sweet-home'
LOG_DIR="$HOME/Library/Application Support/HomeSweetHome/updater"
mkdir -p "$LOG_DIR"
[[ -d "$APP_PATH" ]] || exit 0
[[ ! -L "$APP_PATH" ]] || exit 0
PLIST="$APP_PATH/Contents/Info.plist"
BUDDY=/usr/libexec/PlistBuddy
[[ -f "$PLIST" ]] || exit 0
bundle_id="$($BUDDY -c 'Print CFBundleIdentifier' "$PLIST" 2>/dev/null || true)"
[[ "$bundle_id" == 'work.lucascruz.home' ]] || exit 0
if /usr/bin/pgrep -f '/Home\.app/Contents/MacOS/Home([[:space:]]|$)' >/dev/null 2>&1; then exit 0; fi
CURRENT="$($BUDDY -c 'Print CFBundleShortVersionString' "$PLIST")"
release_json="$(/usr/bin/curl --connect-timeout 8 --max-time 20 -fsSL -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/${REPO}/releases/latest" 2>/dev/null || true)"
[[ -n "$release_json" ]] || exit 0
TMP=$(mktemp -d "${TMPDIR:-/tmp}/home-release-check.XXXXXX") || exit 0
trap 'rm -rf "$TMP"' EXIT
printf '%s\n' "$release_json" > "$TMP/release.json"
tag="$(/usr/bin/plutil -extract tag_name raw -o - "$TMP/release.json" 2>/dev/null || true)"
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 0
LATEST="${tag#v}"
version_number() { local a b c; IFS=. read -r a b c <<< "$1"; printf '%06d%06d%06d' "${a:-0}" "${b:-0}" "${c:-0}"; }
[[ "$(version_number "$LATEST")" > "$(version_number "$CURRENT")" ]] || exit 0
url="https://github.com/${REPO}/releases/download/${tag}/Home-macOS.zip"
sha_url="${url}.sha256"
/usr/bin/curl --connect-timeout 12 --max-time 240 -fLsS "$url" -o "$TMP/update.zip" || exit 0
/usr/bin/curl --connect-timeout 12 --max-time 20 -fLsS "$sha_url" -o "$TMP/update.sha256" || exit 0
expected="$(head -n 1 "$TMP/update.sha256" | awk '{print $1}')"
[[ "$expected" =~ ^[a-fA-F0-9]{64}$ ]] || exit 0
actual="$(/usr/bin/shasum -a 256 "$TMP/update.zip" | awk '{print $1}')"
[[ "$expected" == "$actual" ]] || exit 0
/usr/bin/unzip -q "$TMP/update.zip" 'Home.app/*' -d "$TMP/extracted" || exit 0
CANDIDATE="$TMP/extracted/Home.app"
[[ -f "$CANDIDATE/Contents/Info.plist" ]] || exit 0
[[ "$($BUDDY -c 'Print CFBundleIdentifier' "$CANDIDATE/Contents/Info.plist")" == "$bundle_id" ]] || exit 0
[[ "$($BUDDY -c 'Print CFBundleShortVersionString' "$CANDIDATE/Contents/Info.plist")" == "$LATEST" ]] || exit 0
/usr/bin/codesign --verify --deep "$CANDIDATE" >/dev/null 2>&1 || exit 0
# We only replace apps within the writable user-owned install folder.
DEST_DIR="$(dirname "$APP_PATH")"
[[ -w "$DEST_DIR" && -w "$APP_PATH" ]] || exit 0
STAGED="$DEST_DIR/.Home-staged-$$.app"
BACKUP="$DEST_DIR/.Home-backup-$$.app"
/usr/bin/ditto "$CANDIDATE" "$STAGED"
/usr/bin/codesign --verify --deep "$STAGED" >/dev/null 2>&1 || { rm -rf "$STAGED"; exit 0; }
# Check again before swapping to avoid replacing a running application.
if /usr/bin/pgrep -f '/Home\.app/Contents/MacOS/Home([[:space:]]|$)' >/dev/null 2>&1; then rm -rf "$STAGED"; exit 0; fi
mv "$APP_PATH" "$BACKUP" || { rm -rf "$STAGED"; exit 0; }
if mv "$STAGED" "$APP_PATH"; then
 rm -rf "$BACKUP"
 printf '%s Updated Home %s -> %s\n' "$(date)" "$CURRENT" "$LATEST" >> "$LOG_DIR/history.log"
else
 mv "$BACKUP" "$APP_PATH" || true
 exit 1
fi
