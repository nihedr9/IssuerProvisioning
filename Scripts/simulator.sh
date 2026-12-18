#!/bin/bash
#
# Prints the xcodebuild destination of an available iPhone simulator.

set -euo pipefail

usage() {
    cat <<EOF
Usage:
  Scripts/simulator.sh            An iPhone with the newest iOS installed.
  Scripts/simulator.sh --oldest   An iPhone with the oldest iOS installed.
EOF
}

case "${1:-}" in
    "")       pick=tail ;;
    --oldest) pick=head ;;
    -h|--help) usage; exit 0 ;;
    *)        usage >&2; exit 1 ;;
esac

# Lines look like "-- iOS 27.2 --", then "    iPhone 17 (UDID) (Shutdown)".
simulator="$(xcrun simctl list devices available | awk '
    /^-- iOS [0-9.]+ --$/ { version = $3; next }
    /^-- / { version = ""; next }
    version != "" && /^ +iPhone / && match($0, /[(][0-9A-F-]{36}[)]/) {
        print version, substr($0, RSTART + 1, RLENGTH - 2)
    }
' | sort -V | "$pick" -n 1)"

[ -n "$simulator" ] || { echo "error: no iPhone simulator is available" >&2; exit 1; }
echo "platform=iOS Simulator,id=${simulator#* }"
echo "Simulator: iOS ${simulator%% *}" >&2
