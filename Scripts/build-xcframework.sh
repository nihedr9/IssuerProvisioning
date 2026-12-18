#!/bin/bash
#
# Builds, signs and packages IssuerProvisioning.xcframework and its documentation from the last commit.

set -euo pipefail

readonly NAME="IssuerProvisioning"
readonly TEST_DESTINATION="${TEST_DESTINATION:-platform=iOS Simulator,name=iPhone 17}"

usage() {
    cat <<EOF
Usage:
  Scripts/build-xcframework.sh --identity <certificate> [--keychain <file>]
  Scripts/build-xcframework.sh --rehearsal [--identity <certificate>]

  --identity   Name or SHA-1 of the signing certificate. List yours with:
               security find-identity -v -p codesigning
  --keychain   Keychain file that contains the certificate, if it is not in the default one.
  --rehearsal  Runs every step but skips the release checks. Without --identity, the result has
               no real signature. Never ship it.

  TEST_DESTINATION selects the simulator. Now: $TEST_DESTINATION
EOF
}

step() { printf '\n==> %s\n' "$1"; }
fail() { printf 'error: %s\n' "$1" >&2; exit 1; }

identity=""
keychain=""
rehearsal=false

while [ $# -gt 0 ]; do
    case "$1" in
        --identity)  [ $# -ge 2 ] || fail "--identity needs a value"; identity="$2"; shift 2 ;;
        --keychain)  [ $# -ge 2 ] || fail "--keychain needs a value"; keychain="$2"; shift 2 ;;
        --rehearsal) rehearsal=true; shift ;;
        -h|--help)   usage; exit 0 ;;
        *)           usage >&2; fail "unknown option: $1" ;;
    esac
done

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

# The build runs in a temporary copy of the last commit. The result always matches a commit, and the
# debug symbols do not contain the path of someone's home folder.
work="$(mktemp -d "${TMPDIR:-/tmp}/$NAME.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir "$work/source"
git archive HEAD | tar -x -C "$work/source"

xcode() {
    local log="$work/$1.log"; shift
    if ! xcodebuild -project "$work/source/$NAME.xcodeproj" -scheme "$NAME" \
        -derivedDataPath "$work/derived" "$@" > "$log" 2>&1; then
        grep -E "error:|✘|failed" "$log" >&2 || tail -n 30 "$log" >&2
        fail "xcodebuild failed"
    fi
}

sign() {
    local options=(--force --sign "$identity")
    [ -z "$keychain" ] || options+=(--keychain "$keychain")
    # An ad hoc signature cannot have a timestamp.
    [ "$identity" = "-" ] || options+=(--timestamp)
    codesign "${options[@]}" "$1"
}

version="$(xcodebuild -project "$work/source/$NAME.xcodeproj" -target "$NAME" -configuration Release \
    -showBuildSettings 2>/dev/null | awk '$1 == "MARKETING_VERSION" { print $3 }')"
[ -n "$version" ] || fail "MARKETING_VERSION is not set in the project"

if $rehearsal; then
    step "Rehearsal of $NAME $version: do not ship the result"
    identity="${identity:--}"
    output="$root/build/rehearsal"
    rm -rf "$output"
else
    step "Checking that $NAME $version can be released"
    output="$root/build/release/$version"

    [ -n "$identity" ] || { usage >&2; fail "--identity is required"; }
    [ "$identity" != "-" ] || fail "an ad hoc signature does not identify the author"
    [ -z "$(git status --porcelain)" ] || fail "there are uncommitted changes"
    [ "$(git rev-parse -q --verify "refs/tags/$version^{commit}")" = "$(git rev-parse HEAD)" ] \
        || fail "the last commit does not have the tag $version"
    grep -q "^## $version " CHANGELOG.md || fail "CHANGELOG.md does not describe $version"
    [ ! -e "$output" ] || fail "$version was already built. Use a new version, or delete $output"

    # Apps built with a beta Xcode are refused by the App Store.
    license="$(plutil -extract licenseType raw "$(xcode-select -p)/../Resources/LicenseInfo.plist" 2>/dev/null)" \
        || fail "cannot tell whether this Xcode is a beta"
    [ "$license" != "Beta" ] || fail "this Xcode is a beta. Select a release version with xcode-select"
fi

# A wrong certificate is reported now, not after the build.
touch "$work/probe"
sign "$work/probe" 2> "$work/sign.log" || { cat "$work/sign.log" >&2; fail "cannot sign with \"$identity\""; }

step "Running the tests"
xcode test test -destination "$TEST_DESTINATION"
grep "Test run with" "$work/test.log" || fail "no test was run"

step "Building for devices and simulators"
# SKIP_INSTALL stays YES in the project, so that customers who use the sources can archive their app.
xcode device archive -destination "generic/platform=iOS" -archivePath "$work/device" SKIP_INSTALL=NO
xcode simulator archive -destination "generic/platform=iOS Simulator" -archivePath "$work/simulator" SKIP_INSTALL=NO

step "Building the documentation"
"$work/source/Scripts/build-documentation.sh" "$work/documentation"
documentation="$work/documentation/$NAME.doccarchive"

# The result is copied to the output folder only when every check has passed.
result="$work/result"
mkdir "$result"
xcframework="$result/$NAME.xcframework"
arguments=()
for archive in "$work/device.xcarchive" "$work/simulator.xcarchive"; do
    arguments+=(-framework "$archive/Products/Library/Frameworks/$NAME.framework")
    arguments+=(-debug-symbols "$archive/dSYMs/$NAME.framework.dSYM")
done
xcodebuild -create-xcframework "${arguments[@]}" -output "$xcframework" > "$work/create.log" 2>&1 \
    || { cat "$work/create.log" >&2; fail "cannot create the XCFramework"; }

step "Checking the content"
check_slice() {
    local slice="$1"; shift
    local folder="$xcframework/$slice"
    local framework="$folder/$NAME.framework"
    local architecture
    for architecture in "$@"; do
        lipo "$framework/$NAME" -verify_arch "$architecture" || fail "$slice does not support $architecture"
    done
    [ "$(plutil -extract CFBundleShortVersionString raw "$framework/Info.plist")" = "$version" ] \
        || fail "$slice does not have the version $version"
    plutil -lint -s "$framework/PrivacyInfo.xcprivacy" || fail "$slice has no valid privacy manifest"
    ls "$framework/Modules/$NAME.swiftmodule/"*.swiftinterface > /dev/null || fail "$slice has no Swift interface"
    [ -d "$folder/dSYMs/$NAME.framework.dSYM" ] || fail "$slice has no debug symbols"
}
# Apps that enable pointer authentication need arm64e.
check_slice ios-arm64_arm64e arm64 arm64e
check_slice ios-arm64_x86_64-simulator arm64 x86_64
if grep -rqaF "$HOME" "$xcframework" "$documentation"; then fail "the result contains the path $HOME"; fi

step "Signing and packaging"
sign "$xcframework" 2> /dev/null
zip="$result/$NAME-$version.xcframework.zip"
ditto -c -k --keepParent "$xcframework" "$zip"
ditto -c -k --keepParent "$documentation" "$result/$NAME-$version.doccarchive.zip"

# The customer receives the ZIP, so the signature is verified on an extracted copy.
ditto -x -k "$zip" "$work/extracted"
codesign --verify --strict "$work/extracted/$NAME.xcframework" || fail "the signature is not valid"
codesign -dvv "$work/extracted/$NAME.xcframework" 2>&1 | grep -E "^(Authority|TeamIdentifier|Timestamp|Signature=adhoc)" || true

# "swift package" creates a .build folder where it runs.
checksum="$(cd "$work" && swift package compute-checksum "$zip")"
printf '%s  %s\n' "$checksum" "$(basename "$zip")" > "$zip.sha256"

mkdir -p "$(dirname "$output")"
mv "$result" "$output"

step "Done: $NAME $version, commit $(git rev-parse --short HEAD), $(xcodebuild -version | tr '\n' ' ')"
echo "$output/$(basename "$zip")"
echo "SHA-256: $checksum"
if $rehearsal; then echo "This is a rehearsal. Do not ship it."; fi
