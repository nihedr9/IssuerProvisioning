#!/bin/bash
#
# Runs the tests of the Swift package, which customers get when they add the framework by its URL.

set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
destination="${TEST_DESTINATION:-$("$root/Scripts/simulator.sh")}"

# Next to an Xcode project, xcodebuild would build the project, so the package is copied alone.
work="$(mktemp -d "${TMPDIR:-/tmp}/IssuerProvisioning-package.XXXXXX")"
trap 'rm -rf "$work"' EXIT
for path in Package.swift IssuerProvisioning IssuerProvisioningTests IssuerProvisioningPublicAPITests; do
    ditto "$root/$path" "$work/package/$path"
done

cd "$work/package"
if ! xcodebuild test -scheme IssuerProvisioning -destination "$destination" \
    -derivedDataPath "$work/derived" > "$work/test.log" 2>&1; then
    grep -E "error:|✘|failed" "$work/test.log" >&2 || tail -n 30 "$work/test.log" >&2
    echo "error: the package tests failed" >&2
    exit 1
fi
grep -E "Test run with" "$work/test.log"
