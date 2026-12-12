#!/bin/bash
# Canonical Home macOS updater, bundled in Home.pck and copied to a user agent.
# Hash/signature integrity is not Developer ID notarization or a separate vendor
# signature on the update manifest. Releases currently use ad-hoc signatures.
set -euo pipefail
export LC_ALL=C

HOME_UPDATE_REPO='lucazcrus/home-sweet-home'
HOME_UPDATE_BUNDLE='work.lucascruz.home'
HOME_UPDATE_LABEL='work.lucascruz.home.updater'
HOME_UPDATE_SOURCE="${BASH_SOURCE[0]}"
HOME_UPDATE_USER_DIR="${HOME}"
HOME_UPDATE_TEST=0
# Test roots are separate variables; the process HOME is never repurposed.
if [[ "$(uname -s)" != Darwin && "${HOME_UPDATER_TEST_MODE:-0}" == 1 && -d "${HOME_UPDATER_TEST_BIN:-}" && -d "${HOME_UPDATER_TEST_USER_DIR:-}" ]]; then
  HOME_UPDATE_TEST=1
  HOME_UPDATE_USER_DIR="$HOME_UPDATER_TEST_USER_DIR"
fi
HOME_UPDATE_DATA="${HOME_UPDATE_USER_DIR}/Library/Application Support/HomeSweetHome/updater"
HOME_UPDATE_AGENT="${HOME_UPDATE_USER_DIR}/Library/LaunchAgents/${HOME_UPDATE_LABEL}.plist"
HOME_UPDATE_SCRIPT="${HOME_UPDATE_DATA}/check-updates.sh"
HOME_UPDATE_LOCK="${HOME_UPDATE_DATA}/update.lock"
HOME_UPDATE_MARKER="${HOME_UPDATE_DATA}/transaction"
HOME_UPDATE_TMP=''
HOME_UPDATE_LOCKED=0
HOME_UPDATE_APP=''
HOME_UPDATE_STAGE=''
HOME_UPDATE_BACKUP=''

home_tool() {
  local executable="$1"
  shift
  if [[ "$HOME_UPDATE_TEST" == 1 ]]; then executable="${HOME_UPDATER_TEST_BIN}/${executable##*/}"; fi
  "$executable" "$@"
}

home_log() { printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$HOME_UPDATE_DATA/history.log"; }

home_version_key() {
  local major minor patch
  [[ "$1" =~ ^[0-9]{1,9}\.[0-9]{1,9}\.[0-9]{1,9}$ ]] || return 1
  IFS=. read -r major minor patch <<< "$1"
  printf '%09d%09d%09d' "$((10#$major))" "$((10#$minor))" "$((10#$patch))"
}

home_allowed_path() {
  case "$1" in /Applications/Home.app|"$HOME_UPDATE_USER_DIR/Applications/Home.app") return 0 ;; *) return 1 ;; esac
}

home_plist_value() { home_tool /usr/libexec/PlistBuddy -c "Print $2" "$1/Contents/Info.plist" 2>/dev/null; }

home_bundle_valid() {
  local app="$1" expected_version="${2:-}" version executable
  [[ -d "$app" && ! -L "$app" && -f "$app/Contents/Info.plist" && ! -L "$app/Contents/Info.plist" ]] || return 1
  [[ "$(home_plist_value "$app" CFBundleIdentifier)" == "$HOME_UPDATE_BUNDLE" ]] || return 1
  version="$(home_plist_value "$app" CFBundleShortVersionString)" || return 1
  home_version_key "$version" >/dev/null || return 1
  [[ -z "$expected_version" || "$version" == "$expected_version" ]] || return 1
  executable="$(home_plist_value "$app" CFBundleExecutable)" || return 1
  [[ "$executable" == Home && -f "$app/Contents/MacOS/Home" && ! -L "$app/Contents/MacOS/Home" ]] || return 1
  home_tool /usr/bin/codesign --verify --deep --strict "$app" >/dev/null 2>&1
}

home_select_app() {
  local recorded=''
  if [[ -f "$HOME_UPDATE_DATA/app-path" ]]; then IFS= read -r recorded < "$HOME_UPDATE_DATA/app-path" || true; fi
  if [[ -n "${HOME_APP_PATH:-}" ]]; then HOME_UPDATE_APP="$HOME_APP_PATH"
  elif home_allowed_path "$recorded"; then HOME_UPDATE_APP="$recorded"
  elif [[ -d /Applications/Home.app ]]; then HOME_UPDATE_APP=/Applications/Home.app
  else HOME_UPDATE_APP="$HOME_UPDATE_USER_DIR/Applications/Home.app"; fi
  home_allowed_path "$HOME_UPDATE_APP" || return 1
  [[ ! -L "$HOME_UPDATE_APP" ]] || return 1
  HOME_UPDATE_STAGE="${HOME_UPDATE_APP%/*}/.Home-update-staging.app"
  HOME_UPDATE_BACKUP="${HOME_UPDATE_APP%/*}/.Home-update-previous.app"
}

home_running() {
  local escaped
  escaped="$(printf '%s' "$HOME_UPDATE_APP/Contents/MacOS/Home" | sed 's/[][\\.^$*+?{}()|]/\\&/g')"
  home_tool /usr/bin/pgrep -f "^${escaped}([[:space:]]|$)" >/dev/null 2>&1
}

home_marker_owned() {
  [[ -f "$HOME_UPDATE_MARKER" && ! -L "$HOME_UPDATE_MARKER" ]] || return 1
  local format destination
  { IFS= read -r format; IFS= read -r destination; } < "$HOME_UPDATE_MARKER" || return 1
  [[ "$format" == home-update-v1 && "$destination" == "$HOME_UPDATE_APP" ]]
}

home_cleanup() {
  local status=$?
  trap - EXIT INT TERM
  if [[ -n "$HOME_UPDATE_TMP" && -d "$HOME_UPDATE_TMP" ]]; then rm -rf "$HOME_UPDATE_TMP"; fi
  if [[ "$HOME_UPDATE_LOCKED" == 1 ]]; then
    # Do not delete the rollback copy: it is needed after an interrupted swap.
    if home_marker_owned && [[ ! -e "$HOME_UPDATE_BACKUP" ]]; then
      [[ ! -e "$HOME_UPDATE_STAGE" ]] || rm -rf "$HOME_UPDATE_STAGE"
      rm -f "$HOME_UPDATE_MARKER"
    fi
    rm -f "$HOME_UPDATE_LOCK/pid"
    rmdir "$HOME_UPDATE_LOCK" 2>/dev/null || true
  fi
  case "$HOME_UPDATE_SOURCE" in "$HOME_UPDATE_DATA"/bootstrap-[0-9]*.sh) rm -f "$HOME_UPDATE_SOURCE" ;; esac
  exit "$status"
}

home_lock() {
  local owner='' modified now
  if ! mkdir "$HOME_UPDATE_LOCK" 2>/dev/null; then
    [[ -d "$HOME_UPDATE_LOCK" && ! -L "$HOME_UPDATE_LOCK" ]] || return 1
    if [[ -f "$HOME_UPDATE_LOCK/pid" ]]; then IFS= read -r owner < "$HOME_UPDATE_LOCK/pid" || true; fi
    if [[ "$owner" =~ ^[0-9]+$ ]] && kill -0 "$owner" 2>/dev/null; then return 1; fi
    if [[ -z "$owner" ]]; then
      # Do not steal a new lock before its owner has written the PID.
      modified="$(home_tool /usr/bin/stat -f '%m' "$HOME_UPDATE_LOCK" 2>/dev/null || printf '0')"
      now="$(date +%s)"
      [[ "$modified" =~ ^[0-9]+$ && $((now - modified)) -gt 600 ]] || return 1
    fi
    rm -f "$HOME_UPDATE_LOCK/pid"
    rmdir "$HOME_UPDATE_LOCK" 2>/dev/null || return 1
    mkdir "$HOME_UPDATE_LOCK" 2>/dev/null || return 1
  fi
  HOME_UPDATE_LOCKED=1
  printf '%s\n' "$$" > "$HOME_UPDATE_LOCK/pid"
}

home_initialize() {
  [[ "$(uname -s)" == Darwin || "$HOME_UPDATE_TEST" == 1 ]] || return 1
  [[ ! -L "$HOME_UPDATE_DATA" && ! -L "$HOME_UPDATE_AGENT" ]] || return 1
  umask 077
  mkdir -p "$HOME_UPDATE_DATA" || return 1
  chmod 700 "$HOME_UPDATE_DATA" || return 1
  trap home_cleanup EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  home_lock
}

home_recover() {
  if [[ ! -e "$HOME_UPDATE_MARKER" ]]; then
    if [[ -e "$HOME_UPDATE_STAGE" || -e "$HOME_UPDATE_BACKUP" ]]; then
      home_log 'Unrecognized staging/backup folder preserved; update skipped.'
      return 1
    fi
    return 0
  fi
  home_marker_owned || { home_log 'Another installation has a pending transaction; update skipped.'; return 1; }
  home_running && return 1
  if [[ ! -d "$HOME_UPDATE_APP" && -d "$HOME_UPDATE_BACKUP" ]]; then
    home_bundle_valid "$HOME_UPDATE_BACKUP" || return 1
    home_tool /bin/mv "$HOME_UPDATE_BACKUP" "$HOME_UPDATE_APP" || return 1
    home_log 'Recovered Home after an interrupted application replacement.'
  fi
  if [[ -e "$HOME_UPDATE_BACKUP" ]]; then
    home_bundle_valid "$HOME_UPDATE_APP" || return 1
    home_bundle_valid "$HOME_UPDATE_BACKUP" || return 1
    rm -rf "$HOME_UPDATE_BACKUP"
  fi
  [[ ! -e "$HOME_UPDATE_STAGE" ]] || rm -rf "$HOME_UPDATE_STAGE"
  rm -f "$HOME_UPDATE_MARKER"
}

home_replace_app() {
  local candidate="$1" version="$2" destination="${HOME_UPDATE_APP%/*}"
  home_bundle_valid "$candidate" "$version" || return 1
  [[ -d "$destination" && -w "$destination" && ! -L "$HOME_UPDATE_APP" ]] || return 1
  [[ ! -e "$HOME_UPDATE_APP" || -w "$HOME_UPDATE_APP" ]] || return 1
  home_running && return 1
  home_recover || return 1
  printf 'home-update-v1\n%s\n' "$HOME_UPDATE_APP" > "$HOME_UPDATE_MARKER.tmp" || return 1
  home_tool /bin/mv "$HOME_UPDATE_MARKER.tmp" "$HOME_UPDATE_MARKER" || return 1
  home_tool /usr/bin/ditto "$candidate" "$HOME_UPDATE_STAGE" || return 1
  home_bundle_valid "$HOME_UPDATE_STAGE" "$version" || return 1
  home_running && return 1
  if [[ -d "$HOME_UPDATE_APP" ]]; then home_tool /bin/mv "$HOME_UPDATE_APP" "$HOME_UPDATE_BACKUP" || return 1; fi
  if ! home_tool /bin/mv "$HOME_UPDATE_STAGE" "$HOME_UPDATE_APP"; then
    [[ ! -d "$HOME_UPDATE_BACKUP" ]] || home_tool /bin/mv "$HOME_UPDATE_BACKUP" "$HOME_UPDATE_APP" || return 1
    home_log 'Application replacement failed; the previous Home was restored.'
    return 1
  fi
  if ! home_bundle_valid "$HOME_UPDATE_APP" "$version"; then
    if ! home_running && [[ -d "$HOME_UPDATE_BACKUP" ]]; then
      home_tool /bin/mv "$HOME_UPDATE_APP" "$HOME_UPDATE_STAGE" || return 1
      home_tool /bin/mv "$HOME_UPDATE_BACKUP" "$HOME_UPDATE_APP" || return 1
      home_log 'Application validation failed; the previous Home was restored.'
    fi
    return 1
  fi
  [[ ! -e "$HOME_UPDATE_BACKUP" ]] || rm -rf "$HOME_UPDATE_BACKUP"
  rm -f "$HOME_UPDATE_MARKER"
}

home_write_agent_plist() {
  local plist_tmp="$1"
  # Native string arguments escape XML correctly, including ampersands/quotes.
  home_tool /usr/bin/plutil -create xml1 "$plist_tmp"
  home_tool /usr/bin/plutil -insert Label -string "$HOME_UPDATE_LABEL" "$plist_tmp"
  home_tool /usr/bin/plutil -insert ProgramArguments -json '[]' "$plist_tmp"
  home_tool /usr/bin/plutil -insert ProgramArguments.0 -string /bin/bash "$plist_tmp"
  home_tool /usr/bin/plutil -insert ProgramArguments.1 -string "$HOME_UPDATE_SCRIPT" "$plist_tmp"
  home_tool /usr/bin/plutil -insert EnvironmentVariables -json '{}' "$plist_tmp"
  home_tool /usr/bin/plutil -insert EnvironmentVariables.HOME_APP_PATH -string "$HOME_UPDATE_APP" "$plist_tmp"
  home_tool /usr/bin/plutil -insert RunAtLoad -bool YES "$plist_tmp"
  home_tool /usr/bin/plutil -insert StartInterval -integer 21600 "$plist_tmp"
  home_tool /usr/bin/plutil -insert ProcessType -string Background "$plist_tmp"
  home_tool /usr/bin/plutil -insert StandardOutPath -string "$HOME_UPDATE_DATA/updates.log" "$plist_tmp"
  home_tool /usr/bin/plutil -insert StandardErrorPath -string "$HOME_UPDATE_DATA/errors.log" "$plist_tmp"
  home_tool /usr/bin/plutil -lint "$plist_tmp" >/dev/null
}

home_validate_agent_plist() {
  [[ "$(uname -s)" == Darwin || "$HOME_UPDATE_TEST" == 1 ]] || return 1
  HOME_UPDATE_TMP="$(mktemp -d "${TMPDIR:-/tmp}/home-agent-validation.XXXXXX")"
  trap home_cleanup EXIT
  HOME_UPDATE_APP="$HOME_UPDATE_USER_DIR/Applications/Home.app"
  home_write_agent_plist "$HOME_UPDATE_TMP/agent.plist"
  [[ "$(home_tool /usr/bin/plutil -extract EnvironmentVariables.HOME_APP_PATH raw -o - "$HOME_UPDATE_TMP/agent.plist")" == "$HOME_UPDATE_APP" ]]
  printf '%s\n' 'Home LaunchAgent plist validated without installing an agent.'
}

home_install_agent() {
  local plist_tmp script_tmp registered=0 changed=1 uid
  home_allowed_path "$HOME_UPDATE_APP" || return 1
  home_bundle_valid "$HOME_UPDATE_APP" || return 1
  [[ -w "${HOME_UPDATE_APP%/*}" && -w "$HOME_UPDATE_APP" ]] || { home_log 'Installed application is not writable; no duplicate was created.'; return 1; }
  mkdir -p "$HOME_UPDATE_USER_DIR/Library/LaunchAgents"
  script_tmp="$HOME_UPDATE_DATA/check-updates.sh.new"
  cp "$HOME_UPDATE_SOURCE" "$script_tmp"
  chmod 700 "$script_tmp"
  home_tool /bin/mv "$script_tmp" "$HOME_UPDATE_SCRIPT"
  printf '%s\n' "$HOME_UPDATE_APP" > "$HOME_UPDATE_DATA/app-path.new"
  home_tool /bin/mv "$HOME_UPDATE_DATA/app-path.new" "$HOME_UPDATE_DATA/app-path"
  plist_tmp="$HOME_UPDATE_DATA/agent.new.plist"
  rm -f "$plist_tmp"
  home_write_agent_plist "$plist_tmp"
  uid="$(id -u)"
  if home_tool /bin/launchctl print "gui/$uid/$HOME_UPDATE_LABEL" >/dev/null 2>&1; then registered=1; fi
  if [[ -f "$HOME_UPDATE_AGENT" ]] && cmp -s "$plist_tmp" "$HOME_UPDATE_AGENT"; then changed=0; fi
  if [[ "$changed" == 1 ]]; then home_tool /bin/mv "$plist_tmp" "$HOME_UPDATE_AGENT"; else rm -f "$plist_tmp"; fi
  if [[ "$registered" == 0 || "$changed" == 1 ]]; then
    home_tool /bin/launchctl bootout "gui/$uid/$HOME_UPDATE_LABEL" >/dev/null 2>&1 || true
    if ! home_tool /bin/launchctl bootstrap "gui/$uid" "$HOME_UPDATE_AGENT"; then
      home_log 'Updater files installed; launchd registration failed and will retry when Home opens.'
      return 1
    fi
    home_log "Automatic updates registered for $HOME_UPDATE_APP (every six hours, while closed)."
  fi
}

home_archive_safe() {
  local entry found=0
  while IFS= read -r entry; do
    case "$entry" in /*|../*|*/../*|*/..|*\\*) return 1 ;; esac
    [[ "$entry" != Home.app/* ]] || found=1
  done < "$1"
  [[ "$found" == 1 ]]
}

home_check_release() {
  local current current_key latest latest_key tag expected actual url release_json
  home_recover || return 0
  [[ -d "$HOME_UPDATE_APP" ]] || return 0
  home_bundle_valid "$HOME_UPDATE_APP" || return 0
  home_running && return 0
  [[ -w "${HOME_UPDATE_APP%/*}" && -w "$HOME_UPDATE_APP" ]] || return 0
  current="$(home_plist_value "$HOME_UPDATE_APP" CFBundleShortVersionString)"
  current_key="$(home_version_key "$current")" || return 0
  HOME_UPDATE_TMP="$(mktemp -d "${TMPDIR:-/tmp}/home-release-check.XXXXXX")" || return 0
  release_json="$HOME_UPDATE_TMP/release.json"
  home_tool /usr/bin/curl --connect-timeout 8 --max-time 20 -fsSL -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/$HOME_UPDATE_REPO/releases/latest" -o "$release_json" 2>/dev/null || return 0
  tag="$(home_tool /usr/bin/plutil -extract tag_name raw -o - "$release_json" 2>/dev/null || true)"
  [[ "$tag" =~ ^v[0-9]{1,9}\.[0-9]{1,9}\.[0-9]{1,9}$ ]] || return 0
  latest="${tag#v}"
  latest_key="$(home_version_key "$latest")" || return 0
  [[ "$latest_key" > "$current_key" ]] || return 0
  url="https://github.com/$HOME_UPDATE_REPO/releases/download/$tag/Home-macOS.zip"
  home_tool /usr/bin/curl --connect-timeout 12 --max-time 600 --max-filesize 1073741824 -fLsS "$url" -o "$HOME_UPDATE_TMP/update.zip" || return 0
  home_tool /usr/bin/curl --connect-timeout 12 --max-time 20 -fLsS "$url.sha256" -o "$HOME_UPDATE_TMP/update.sha256" || return 0
  expected="$(awk 'NR==1 {print tolower($1); exit}' "$HOME_UPDATE_TMP/update.sha256")"
  [[ "$expected" =~ ^[a-f0-9]{64}$ ]] || return 0
  actual="$(home_tool /usr/bin/shasum -a 256 "$HOME_UPDATE_TMP/update.zip" | awk '{print $1}')"
  [[ "$expected" == "$actual" ]] || { home_log 'Release checksum did not match; existing Home preserved.'; return 0; }
  home_tool /usr/bin/unzip -Z1 "$HOME_UPDATE_TMP/update.zip" > "$HOME_UPDATE_TMP/archive-paths" || return 0
  home_archive_safe "$HOME_UPDATE_TMP/archive-paths" || { home_log 'Release archive had unexpected paths; existing Home preserved.'; return 0; }
  home_tool /usr/bin/unzip -q "$HOME_UPDATE_TMP/update.zip" 'Home.app/*' -d "$HOME_UPDATE_TMP/extracted" || return 0
  if home_replace_app "$HOME_UPDATE_TMP/extracted/Home.app" "$latest"; then
    home_log "Updated Home $current -> $latest at $HOME_UPDATE_APP."
  else home_log 'Update could not be installed; existing app/rollback preserved.'; fi
}

home_install_package() {
  local source_app="$1" source_version current_key source_key
  home_bundle_valid "$source_app" || { printf '%s\n' 'O aplicativo do pacote não passou pela verificação de integridade.' >&2; return 1; }
  source_version="$(home_plist_value "$source_app" CFBundleShortVersionString)"
  if [[ "$HOME_UPDATE_APP" == "$HOME_UPDATE_USER_DIR/Applications/Home.app" ]]; then mkdir -p "$HOME_UPDATE_USER_DIR/Applications"; fi
  home_recover || return 1
  if [[ -d "$HOME_UPDATE_APP" ]]; then
    home_bundle_valid "$HOME_UPDATE_APP" || return 1
    current_key="$(home_version_key "$(home_plist_value "$HOME_UPDATE_APP" CFBundleShortVersionString)")"
    source_key="$(home_version_key "$source_version")"
    if [[ "$source_key" < "$current_key" || "$source_key" == "$current_key" ]]; then
      home_install_agent
      printf 'Home já está atualizado em: %s\n' "$HOME_UPDATE_APP"
      return 0
    fi
  fi
  if home_running; then printf '%s\n' 'Feche o Home antes de substituir o aplicativo. Seu projeto permanece salvo.' >&2; return 1; fi
  home_replace_app "$source_app" "$source_version" || return 1
  home_install_agent
  printf 'Home instalado em: %s\n' "$HOME_UPDATE_APP"
  printf '%s\n' 'As próximas atualizações usam este mesmo aplicativo e o mesmo ícone do Dock.'
}

home_main() {
  if [[ "${1:-}" == --validate-agent-plist ]]; then home_validate_agent_plist; return; fi
  if ! home_initialize; then
    if [[ "${1:-}" == --install-package ]]; then
      printf '%s\n' 'Não foi possível obter acesso exclusivo para instalar o Home. Nenhum aplicativo foi alterado.' >&2
      return 75
    fi
    return 0
  fi
  case "${1:-}" in
    --install-agent)
      [[ $# == 2 ]] || return 1
      HOME_APP_PATH="$2"
      home_select_app || return 0
      home_install_agent
      ;;
    --install-package)
      [[ $# == 2 ]] || return 1
      home_select_app || return 1
      home_install_package "$2"
      ;;
    '') home_select_app || return 0; home_check_release ;;
    *) return 1 ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then home_main "$@"; fi
