#!/bin/bash
# Executed only by the owner-dispatched macOS job; no system installs or sudo.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p evidence
E="$PWD/evidence"
touch "$E/build.log" "$E/test.log" "$E/console.log"
exec > >(tee -a "$E/driver.log") 2>&1
trap 'rc=$?; echo "script_exit=$rc" >> "$E/exit-codes.txt"' EXIT
run() {
  local label="$1"; shift
  printf '%q ' "$@" >> "$E/commands.txt"; printf '\n' >> "$E/commands.txt"
  set +e
  "$@" > "$E/$label.log" 2>&1
  local rc=$?
  set -e
  cat "$E/$label.log"
  echo "$label=$rc" >> "$E/exit-codes.txt"
  return "$rc"
}
printf 'run=%s/%s/actions/runs/%s\ncommit=%s\nimage=%s\n' "$GITHUB_SERVER_URL" "$GITHUB_REPOSITORY" "$GITHUB_RUN_ID" "$GITHUB_SHA" "${ImageVersion:-unknown}" > "$E/run.txt"
run sw_vers sw_vers
# DEVELOPER_DIR selects the installed Xcode without changing global state.
run xcode-select xcode-select -p
test "$(xcode-select -p)" = "$DEVELOPER_DIR"
run xcode-version xcodebuild -version
run runtimes xcrun simctl list runtimes
run swift-version swift --version
run download curl --fail --location --output "$E/xcodegen.zip" https://github.com/yonaskolb/XcodeGen/releases/download/2.44.1/xcodegen.zip
run archive-hash shasum -a 256 "$E/xcodegen.zip"
run unpack unzip -q "$E/xcodegen.zip" -d "$E/generator"
GEN="$E/generator/xcodegen/bin/xcodegen"
run generator-version "$GEN" --version
grep -q '2.44.1' "$E/generator-version.log"
run generate "$GEN" generate --spec project.yml
run create xcrun simctl create P0Hello com.apple.CoreSimulator.SimDeviceType.iPhone-16 com.apple.CoreSimulator.SimRuntime.iOS-18-5
DEVICE=$(tail -n 1 "$E/create.log")
run boot xcrun simctl boot "$DEVICE"
run bootstatus xcrun simctl bootstatus "$DEVICE" -b
ARGS=(-project P0Hello.xcodeproj -scheme P0Hello -destination "platform=iOS Simulator,id=$DEVICE" -derivedDataPath "$PWD/DerivedData" CODE_SIGNING_ALLOWED=NO)
run build xcodebuild "${ARGS[@]}" build-for-testing
run install xcrun simctl install "$DEVICE" DerivedData/Build/Products/Debug-iphonesimulator/P0Hello.app
run launch xcrun simctl launch "$DEVICE" org.pokecubemobile.p0hello
TEST_RC=0
run test xcodebuild "${ARGS[@]}" -parallel-testing-enabled NO -resultBundlePath "$E/Hello.xcresult" test-without-building || TEST_RC=$?
run relaunch xcrun simctl launch --terminate-running-process "$DEVICE" org.pokecubemobile.p0hello
sleep 3
run screenshot xcrun simctl io "$DEVICE" screenshot "$E/screenshot.png"
run console xcrun simctl spawn "$DEVICE" log show --last 10m --style compact --predicate 'eventMessage CONTAINS "P0_HELLO_WORLD"'
run marker grep P0_HELLO_WORLD "$E/console.log"
run shutdown xcrun simctl shutdown "$DEVICE"
exit "$TEST_RC"
