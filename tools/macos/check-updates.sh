#!/bin/bash
# Development wrapper. The canonical standalone runtime is bundled in assets.
set -euo pipefail
source_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
exec /bin/bash "$source_directory/assets/platform/check-updates.sh" "$@"
