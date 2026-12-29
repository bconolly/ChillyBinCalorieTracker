#!/usr/bin/env bash
# Builds the app and runs its tests in an iPhone simulator. Results go under dist/.
set -euo pipefail
[[ $(uname -s) == Darwin ]] || { echo "app-test.sh: needs a Mac with Xcode 27. Elsewhere, run: swift test --package-path Domain" >&2; exit 2; }
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
# The OS is named because not every installed iOS has this iPhone.
destination=${APP_TEST_DESTINATION:-platform=iOS Simulator,name=iPhone 17,OS=27.0}
# An earlier run's screenshots must not pass as this run's proof.
rm -rf dist/proof dist/AppTests.xcresult
mkdir -p dist/proof
# xcodebuild hands TEST_RUNNER_ variables to the tests, which save screenshots there.
export TEST_RUNNER_PROOF_DIR="$root/dist/proof"
# A fresh machine can take minutes to start its first simulator.
xcodebuild test \
  -project App/ChillyBin.xcodeproj \
  -scheme ChillyBin \
  -destination "$destination" \
  -destination-timeout 600 \
  -derivedDataPath dist/DerivedData \
  -resultBundlePath dist/AppTests.xcresult \
  2>&1 | tee dist/app-test.log
