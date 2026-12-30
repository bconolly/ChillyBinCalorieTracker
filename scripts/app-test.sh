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
# A hung run would otherwise hold the Mac until CI gives up on the job.
limit=${APP_TEST_LIMIT_SECONDS:-900}
[[ $limit =~ ^[1-9][0-9]*$ ]] || { echo "app-test.sh: APP_TEST_LIMIT_SECONDS must be a whole number of seconds" >&2; exit 2; }
timed_out=dist/app-test.timed-out
rm -f "$timed_out"
# macOS has no timeout command. Job control gives each background job a process group of its own,
# so that everything it started can be stopped together.
set -m
# A fresh machine can take minutes to start its first simulator.
{
  xcodebuild test \
    -project App/ChillyBin.xcodeproj \
    -scheme ChillyBin \
    -destination "$destination" \
    -destination-timeout 600 \
    -derivedDataPath dist/DerivedData \
    -resultBundlePath dist/AppTests.xcresult \
    2>&1 | tee dist/app-test.log
} </dev/null &
run=$!
{
  sleep "$limit"
  touch "$timed_out"
  kill -TERM -- "-$run"
  sleep 5
  kill -KILL -- "-$run"
} >/dev/null 2>&1 &
watchdog=$!
trap 'kill -TERM -- "-$run" "-$watchdog" 2>/dev/null; exit 130' INT TERM
status=0
wait "$run" || status=$?
if [[ -e $timed_out ]]; then
  # Left to finish, as part of the run may ignore the first signal.
  wait "$watchdog" || true
  echo "app-test.sh: xcodebuild was stopped after $limit seconds (APP_TEST_LIMIT_SECONDS)" >&2
  exit 124
fi
kill -TERM -- "-$watchdog" 2>/dev/null || true
exit "$status"
