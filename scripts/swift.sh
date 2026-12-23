#!/bin/zsh
# Runs swift with the standalone command line tools, so the full Xcode is not required.
# Usage: scripts/swift.sh build | test
set -e
cd "${0:A:h}/.."
export DEVELOPER_DIR=/Library/Developer/CommandLineTools
# The macOS 27 SDK needs a SwiftUI macro plugin that only the full Xcode ships.
export SDKROOT=$DEVELOPER_DIR/SDKs/MacOSX26.5.sdk
command=$1; shift
extra=()
if [[ $command == test ]]; then
  # A separate build folder lets tests and app builds run at the same time.
  export ALMANAK_CORE_ONLY=1
  extra=(--scratch-path .build-tests -Xswiftc -plugin-path -Xswiftc $DEVELOPER_DIR/usr/lib/swift/host/plugins/testing)
fi
exec $DEVELOPER_DIR/usr/bin/swift $command $extra "$@"
