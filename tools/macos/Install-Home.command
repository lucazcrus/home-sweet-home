#!/bin/bash
# Optional first-install convenience. Exported Home also configures its updater
# when opened from /Applications or the user's Applications folder.
set -euo pipefail
package_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
source_app="$package_directory/Home.app"
updater="$package_directory/check-updates.sh"
if [[ ! -d "$source_app" || ! -f "$updater" ]]; then
  printf '%s\n' 'Extraia o ZIP completo antes de instalar o Home.' >&2
  exit 1
fi
if [[ "$(uname -s)" != Darwin ]]; then
  printf '%s\n' 'Este instalador deve ser executado no macOS.' >&2
  exit 1
fi
# The exported icon is already inside the signed bundle; no re-sign is needed.
/bin/bash "$updater" --install-package "$source_app"
registry="$HOME/Library/Application Support/HomeSweetHome/updater/app-path"
if [[ -f "$registry" ]]; then
  IFS= read -r installed_app < "$registry"
  case "$installed_app" in
    /Applications/Home.app|"$HOME/Applications/Home.app") /usr/bin/open "$installed_app" ;;
  esac
fi
