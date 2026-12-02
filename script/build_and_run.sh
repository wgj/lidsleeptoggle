#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

case "${1:-}" in
    ""|--verify|--build-only) ;;
    *) echo "Usage: $0 [--verify|--build-only]" >&2; exit 2 ;;
esac

# Use full Xcode even when xcode-select points to the Command Line Tools.
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
app="$PWD/build/Build/Products/Debug/LidSleepToggle.app"
xcodebuild -project LidSleepToggle.xcodeproj -scheme LidSleepToggle \
    -configuration Debug -destination 'platform=macOS' -derivedDataPath build build
/usr/bin/codesign --verify --deep --strict "$app"

if [[ "${1:-}" == --build-only ]]; then
    echo "$app"
    exit 0
fi

# Restart only this checkout's copy.
executable="$app/Contents/MacOS/LidSleepToggle"
for pid in $(/usr/bin/pgrep -x LidSleepToggle || true); do
    if [[ "$(/bin/ps -ww -p "$pid" -o comm=)" == "$executable" ]]; then
        kill "$pid"
    fi
done
/usr/bin/open -n "$app"
if [[ "${1:-}" == --verify ]]; then
    for ((attempt = 0; attempt < 30; attempt++)); do
        /bin/ps -Aww -o comm= | /usr/bin/grep -Fx "$executable" && exit 0
        sleep 0.2
    done
    echo "The setup app did not stay open." >&2
    exit 1
fi
