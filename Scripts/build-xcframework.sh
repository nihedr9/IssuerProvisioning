#!/bin/bash
#
# Builds, signs and packages the XCFrameworks of IssuerProvisioning and its documentation from the
# last commit.

set -euo pipefail

readonly NAME="IssuerProvisioning"
# Customers need the Xcode a binary was built with, or a newer one. Releases are built with the oldest
# major version that CI tests, so that the most customers can use them.
readonly RELEASE_XCODE_MAJOR=26
# The framework's own tests, and the tests of its public API.
readonly TEST_TARGETS=2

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

  TEST_DESTINATION selects the simulator. By default, an iPhone with the newest iOS installed.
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
# debug symbols do not contain the path of someone's home folder. The logs are kept in build/logs.
work="$(mktemp -d "${TMPDIR:-/tmp}/$NAME.XXXXXX")"
logs="$root/build/logs"
rm -rf "$logs"
trap 'mkdir -p "$logs"; cp "$work"/*.log "$logs/" 2> /dev/null || true; rm -rf "$work"' EXIT
mkdir "$work/source"
git archive HEAD | tar -x -C "$work/source"

xcode() {
    local log="$work/$1.log"; shift
    if ! xcodebuild -project "$work/source/$NAME.xcodeproj" -scheme "$NAME" \
        -derivedDataPath "$work/derived" "$@" > "$log" 2>&1; then
        grep -E "error:|✘|failed" "$log" >&2 || tail -n 30 "$log" >&2
        fail "xcodebuild failed. The logs are in $logs"
    fi
}

# Each test target must report a run with at least one test, and no failure.
check_tests() {
    local log="$work/$1.log"
    local passed
    passed="$(grep -cE "Test run with [1-9][0-9]* tests? in [0-9]+ suites? passed" "$log" || true)"
    grep -E "Test run with" "$log"
    [ "$passed" -eq "$TEST_TARGETS" ] || fail "expected $TEST_TARGETS test runs that passed, found $passed"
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
xcode_version="$(xcodebuild -version | awk 'NR == 1 { print $2 }')"

if $rehearsal; then
    step "Rehearsal of $NAME $version: do not ship the result"
    identity="${identity:--}"
    output="$root/build/rehearsal"
    rm -rf "$output"
else
    step "Checking that $NAME $version can be released"
    output="$root/build/release/$version"
    commit="$(git rev-parse HEAD)"

    [ -n "$identity" ] || { usage >&2; fail "--identity is required"; }
    [ "$identity" != "-" ] || fail "an ad hoc signature does not identify the author"
    [ -z "$(git status --porcelain)" ] || fail "there are uncommitted changes"
    [ "$(git rev-parse -q --verify "refs/tags/$version^{commit}")" = "$commit" ] \
        || fail "the last commit does not have the tag $version"
    grep -q "^## $version " CHANGELOG.md || fail "CHANGELOG.md does not describe $version"
    [ ! -e "$output" ] || fail "$version was already built. Use a new version, or delete $output"

    # Apps built with a beta Xcode are refused by the App Store.
    license="$(plutil -extract licenseType raw "$(xcode-select -p)/../Resources/LicenseInfo.plist" 2>/dev/null)" \
        || fail "cannot tell whether this Xcode is a beta"
    [ "$license" != "Beta" ] || fail "this Xcode is a beta. Select a release version with xcode-select"
    [ "${xcode_version%%.*}" = "$RELEASE_XCODE_MAJOR" ] \
        || fail "this is Xcode $xcode_version. Build releases with Xcode $RELEASE_XCODE_MAJOR, so that customers on Xcode $RELEASE_XCODE_MAJOR can use them"

    # The release must be the code that CI tested.
    command -v gh > /dev/null || fail "the GitHub CLI (gh) is needed to check that CI passed on this commit"
    runs="$(gh run list --commit "$commit" --workflow ci.yml --status success --json databaseId --jq length)" \
        || fail "cannot ask GitHub whether CI passed on this commit"
    [ "$runs" -gt 0 ] || fail "CI has not passed on this commit. Push it and wait for CI"
fi

# A wrong certificate is reported now, not after the build.
touch "$work/probe"
sign "$work/probe" 2> "$work/sign.log" || { cat "$work/sign.log" >&2; fail "cannot sign with \"$identity\""; }

destination="${TEST_DESTINATION:-$("$work/source/Scripts/simulator.sh")}"

step "Running the tests"
xcode test test -destination "$destination"
check_tests test

step "Running the tests on the optimized build that customers get"
xcode test-release test -destination "$destination" -configuration Release ENABLE_TESTABILITY=YES
check_tests test-release

step "Building for devices and simulators"
# SKIP_INSTALL stays YES in the project, so that customers who use the sources can archive their app.
xcode device archive -destination "generic/platform=iOS" -archivePath "$work/device" SKIP_INSTALL=NO
# Only for apps that enable pointer authentication. Since Xcode 26, the App Store reportedly refuses
# an arm64e slice in an app that does not have one, so it is a separate XCFramework.
xcode device-arm64e archive -destination "generic/platform=iOS" -archivePath "$work/device-arm64e" \
    SKIP_INSTALL=NO ENABLE_POINTER_AUTHENTICATION=YES
xcode simulator archive -destination "generic/platform=iOS Simulator" -archivePath "$work/simulator" SKIP_INSTALL=NO

step "Building the documentation"
"$work/source/Scripts/build-documentation.sh" "$work/documentation"
documentation="$work/documentation/$NAME.doccarchive"

# The result is copied to the output folder only when every check has passed.
result="$work/result"
mkdir "$result"

# Creates an XCFramework from a device archive and the simulator archive.
create_xcframework() {
    local name="$1" device="$2"
    local arguments=()
    local archive
    for archive in "$device" "$work/simulator.xcarchive"; do
        arguments+=(-framework "$archive/Products/Library/Frameworks/$NAME.framework")
        arguments+=(-debug-symbols "$archive/dSYMs/$NAME.framework.dSYM")
    done
    xcodebuild -create-xcframework "${arguments[@]}" -output "$result/$name.xcframework" > "$work/create-$name.log" 2>&1 \
        || { cat "$work/create-$name.log" >&2; fail "cannot create $name.xcframework"; }
}
create_xcframework "$NAME" "$work/device.xcarchive"
create_xcframework "$NAME-arm64e" "$work/device-arm64e.xcarchive"

step "Checking the content"
# Fails unless the slice contains exactly these architectures.
check_slice() {
    local xcframework="$1" slice="$2"; shift 2
    local folder="$result/$xcframework.xcframework/$slice"
    local framework="$folder/$NAME.framework"
    [ -d "$framework" ] || fail "$xcframework has no slice $slice"
    [ "$(lipo -archs "$framework/$NAME" | tr ' ' '\n' | sort | xargs)" = "$*" ] \
        || fail "$xcframework $slice contains $(lipo -archs "$framework/$NAME"), not $*"
    [ "$(plutil -extract CFBundleShortVersionString raw "$framework/Info.plist")" = "$version" ] \
        || fail "$xcframework $slice does not have the version $version"
    plutil -lint -s "$framework/PrivacyInfo.xcprivacy" || fail "$xcframework $slice has no valid privacy manifest"
    ls "$framework/Modules/$NAME.swiftmodule/"*.swiftinterface > /dev/null || fail "$xcframework $slice has no Swift interface"
    [ -d "$folder/dSYMs/$NAME.framework.dSYM" ] || fail "$xcframework $slice has no debug symbols"
}
check_slice "$NAME" ios-arm64 arm64
check_slice "$NAME" ios-arm64_x86_64-simulator arm64 x86_64
check_slice "$NAME-arm64e" ios-arm64_arm64e arm64 arm64e
check_slice "$NAME-arm64e" ios-arm64_x86_64-simulator arm64 x86_64
if grep -rqaF "$HOME" "$result" "$documentation"; then fail "the result contains the path $HOME"; fi

step "Signing and packaging"
ditto -c -k --keepParent "$documentation" "$result/$NAME-$version.doccarchive.zip"
for name in "$NAME" "$NAME-arm64e"; do
    sign "$result/$name.xcframework"
    zip="$result/$name-$version.xcframework.zip"
    ditto -c -k --keepParent "$result/$name.xcframework" "$zip"

    # The customer receives the ZIP, so the signature is verified on an extracted copy.
    ditto -x -k "$zip" "$work/extracted-$name"
    codesign --verify --strict "$work/extracted-$name/$name.xcframework" || fail "the signature of $name is not valid"
    codesign -dvv "$work/extracted-$name/$name.xcframework" 2>&1 | grep -E "^(Authority|TeamIdentifier|Timestamp|Signature=adhoc)" || true
done
# Customers check their download with: shasum -a 256 -c SHA256SUMS
(cd "$result" && shasum -a 256 -- *.zip > SHA256SUMS)

mkdir -p "$(dirname "$output")"
mv "$result" "$output"

step "Done: $NAME $version, commit $(git rev-parse --short HEAD), Xcode $xcode_version"
ls -1 "$output"/*.zip "$output/SHA256SUMS"
if $rehearsal; then echo "This is a rehearsal. Do not ship it."; fi
