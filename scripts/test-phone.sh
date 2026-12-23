#!/bin/zsh
# Presses every control of the iPhone or iPad app in a simulator, with sample data. iPad tests start with testPad.
# Usage: scripts/test-phone.sh [simulator id] [test names...]   Set SHOTS=/some/folder to also save pictures.
set -e
cd "${0:A:h}/.."
device=${1:-$(xcrun simctl list devices booted | grep -oE '[0-9A-F-]{36}' | head -1)}
(( $# )) && shift
only=(); for name in "$@"; do [[ $name == testPad* ]] && class=PadUITests || class=PhoneUITests; only+=(-only-testing:PhoneUITests/$class/$name); done
common=(-project Almanak.xcodeproj -scheme AlmanakPhone -destination "id=$device" -derivedDataPath build/xcode)
xcodebuild -quiet $common build-for-testing
# Two test runs on one simulator would press each other's buttons.
while ps -axo command | grep -q "^[^ ]*/xcodebuild test.*$device"; do sleep 3; done
[[ -n $SHOTS ]] && export TEST_RUNNER_SHOTS=$SHOTS
xcodebuild $common -parallel-testing-enabled NO $only test-without-building | grep -E "error:|Test Case.*(passed|failed|skipped)|\*\* TEST"
