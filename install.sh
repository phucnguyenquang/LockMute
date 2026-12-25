#!/bin/zsh
set -eu
cd "${0:A:h}"
app=/Applications/LockMute.app
[[ ! -e "$app" || "${1:-}" == --stage ]] || { echo "Uninstall the existing copy first"; exit 1; }
stage=$(mktemp -d /Applications/.LockMute.XXXXXX)
bundle="$stage/LockMute.app"
c="$bundle/Contents"
mkdir -p "$c/Resources" "$c/MacOS" "$c/Library/LaunchAgents"
plutil -lint Info.plist local.lockmute.agent.v4.plist
cp Info.plist "$c/"
cp Artwork/LockMute.icns "$c/Resources/"
cp local.lockmute.agent.v4.plist "$c/Library/LaunchAgents/"
flags=(-swift-version 5 -O -whole-module-optimization -target arm64-apple-macosx26.0)
swiftc "$flags[@]" Monitor.swift -o "$c/MacOS/LockMuteMonitor"
swiftc "$flags[@]" main.swift Panel.swift Engine.swift Login.swift Planner.swift Tests.swift -o "$c/MacOS/LockMute"
codesign --force --sign - --options runtime "$c/MacOS/LockMuteMonitor"
codesign --force --sign - --options runtime "$bundle"
codesign --verify --strict --deep "$bundle"
"$c/MacOS/LockMute" test
if [[ "${1:-}" == --stage ]]; then echo "$stage"; exit 0; fi
[[ ! -e "$app" ]] || { echo "Uninstall the existing copy first. Build retained at $stage"; exit 1; }
mv "$bundle" "$app"
rmdir "$stage"
"$app/Contents/MacOS/LockMute" register
