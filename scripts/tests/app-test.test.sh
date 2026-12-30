#!/usr/bin/env bash
# Runs app-test.sh against stand-ins for uname and xcodebuild, so it can be checked without a Mac.
set -euo pipefail
scripts=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/repo/scripts"
cp "$scripts/app-test.sh" "$work/repo/scripts/"
printf '#!/bin/sh\necho "$FAKE_SYSTEM"\n' >"$work/bin/uname"
printf '#!/bin/sh\necho "fake xcodebuild $*"\nsleep "${FAKE_SLEEP:-0}"\nexit "$FAKE_STATUS"\n' >"$work/bin/xcodebuild"
chmod +x "$work/bin/"*
failed=0

expect() { # expect <status> <text in output> <case name> <system> <xcodebuild status>
  local status=0
  FAKE_SYSTEM=$4 FAKE_STATUS=$5 PATH="$work/bin:$PATH" bash "$work/repo/scripts/app-test.sh" >"$work/log" 2>&1 || status=$?
  if [[ $status == "$1" ]] && grep -qF -- "$2" "$work/log"; then echo "ok   $3"; else
    echo "FAIL $3: status $status"; cat "$work/log"; failed=1; fi
}

expect 2 "needs a Mac" "refuses to run off a Mac" Linux 0
expect 65 "fake xcodebuild test" "passes a test failure on" Darwin 65
expect 0 "OS=27.0" "names the simulator OS" Darwin 0

mkdir -p "$work/repo/dist/proof"
touch "$work/repo/dist/proof/stale.png"
expect 0 "fake xcodebuild test" "runs over an earlier run" Darwin 0
if [[ -e $work/repo/dist/proof/stale.png ]]; then echo "FAIL clears earlier screenshots"; failed=1; else echo "ok   clears earlier screenshots"; fi

SECONDS=0
FAKE_SLEEP=60 APP_TEST_LIMIT_SECONDS=1 expect 124 "stopped after 1 seconds" "stops a run that hangs" Darwin 0
if ((SECONDS < 30)); then echo "ok   does not wait for the hung run"; else echo "FAIL waited ${SECONDS}s for the hung run"; failed=1; fi
APP_TEST_LIMIT_SECONDS=soon expect 2 "APP_TEST_LIMIT_SECONDS" "refuses a limit that is not a number" Darwin 0

exit "$failed"
