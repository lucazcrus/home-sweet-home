#!/bin/bash
# Bootstrap a stable Dock app and scheduled update checks on the user's Mac.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
APP="$DIR/Home.app"
ICON="$DIR/home-icon.icns"
UPDATER="$DIR/check-updates.sh"
DEST="$HOME/Applications/Home.app"
DATA="$HOME/Library/Application Support/HomeSweetHome/updater"
AGENTS="$HOME/Library/LaunchAgents"
LABEL="work.lucascruz.home.updater"
[[ -d "$APP" && -f "$ICON" && -f "$UPDATER" ]] || { echo 'Extraia o ZIP completo antes de instalar.'; exit 1; }
mkdir -p "$HOME/Applications" "$DATA" "$AGENTS"
BUDDY=/usr/libexec/PlistBuddy
[[ "$($BUDDY -c 'Print CFBundleIdentifier' "$APP/Contents/Info.plist")" == 'work.lucascruz.home' ]] || exit 1
# Replace in the same path; Dock keeps a single bundle identity.
STAGE="$HOME/Applications/.Home-install-$$.app"
BACKUP="$HOME/Applications/.Home-previous-$$.app"
trap 'rm -rf "$STAGE"' EXIT
/usr/bin/ditto "$APP" "$STAGE"
cp "$ICON" "$STAGE/Contents/Resources/icon.icns"
# Updating signed bundle resources requires a local ad-hoc re-sign.
/usr/bin/codesign --force --deep --sign - "$STAGE"
/usr/bin/codesign --verify --deep "$STAGE"
if [[ -d "$DEST" ]]; then mv "$DEST" "$BACKUP"; fi
if mv "$STAGE" "$DEST"; then rm -rf "$BACKUP"; else [[ ! -d "$BACKUP" ]] || mv "$BACKUP" "$DEST"; exit 1; fi
cp "$UPDATER" "$DATA/check-updates.sh"
chmod 700 "$DATA/check-updates.sh"
PLIST="$AGENTS/$LABEL.plist"
cat > "$PLIST" <<PLISTFILE
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$LABEL</string>
<key>ProgramArguments</key><array><string>/bin/bash</string><string>$DATA/check-updates.sh</string></array>
<key>EnvironmentVariables</key><dict><key>HOME_APP_PATH</key><string>$DEST</string></dict>
<key>RunAtLoad</key><true/>
<key>StartInterval</key><integer>21600</integer>
<key>StandardOutPath</key><string>$DATA/updates.log</string>
<key>StandardErrorPath</key><string>$DATA/errors.log</string>
</dict></plist>
PLISTFILE
/usr/bin/plutil -lint "$PLIST"
/bin/launchctl bootout "gui/$(id -u)" "$PLIST" >/dev/null 2>&1 || true
/bin/launchctl bootstrap "gui/$(id -u)" "$PLIST" || echo 'Abra novamente a sessão para ativar a verificação automática.'
echo "Home instalado em: $DEST"
echo 'Arraste Home.app desta pasta Aplicativos para o Dock UMA vez.'
echo 'O atualizador verifica novas releases a cada 6 horas, quando o app está fechado.'
/usr/bin/open "$DEST"
