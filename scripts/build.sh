#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

case "${1:-build}" in
  build)
    xcodebuild -project LangSwitch.xcodeproj -scheme LangSwitch -configuration Debug build CODE_SIGNING_ALLOWED=NO
    ;;
  test)
    xcodebuild -project LangSwitch.xcodeproj -scheme LangSwitch -configuration Debug test CODE_SIGNING_ALLOWED=NO -destination 'platform=macOS'
    ;;
  release)
    xcodebuild -project LangSwitch.xcodeproj -scheme LangSwitch -configuration Release build
    ;;
  *)
    echo "Usage: $0 [build|test|release]" >&2
    exit 1
    ;;
esac
