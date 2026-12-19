#!/bin/zsh
set -eu
cd "${0:A:h}"
app="$HOME/Applications/LockMute.app"
[[ ! -e "$app" ]] || { echo "Uninstall existing copy first"; exit 1; }
mkdir -p "$HOME/Applications"
stage=$(mktemp -d "$HOME/Applications/.LockMute.XXXXXX")
bundle="$stage/LockMute.app"
c="$bundle/Contents"
mkdir -p "$c/MacOS" "$c/Library/LaunchAgents"
plutil -lint Info.plist local.lockmute.agent.v2.plist
cp Info.plist "$c/"
cp local.lockmute.agent.v2.plist "$c/Library/LaunchAgents/"
swiftc -swift-version 5 -O -whole-module-optimization -target arm64-apple-macosx13.0 main.swift Tests.swift -o "$c/MacOS/LockMute"
codesign --force --sign - --options runtime "$bundle"
codesign --verify --strict "$bundle"
"$c/MacOS/LockMute" test
mv "$bundle" "$app"
rmdir "$stage"
"$app/Contents/MacOS/LockMute" register
for i in {1..30}; do
    job=$(launchctl print "gui/$UID/local.lockmute.agent.v2" 2>/dev/null || true)
    pid=$(echo "$job" | awk '$1=="pid" {print $3; exit}')
    if [[ -n "$pid" ]] && [[ "$(ps -p "$pid" -o comm=)" == *LockMute ]]; then
        echo "LockMute running as PID $pid"
        exit 0
    fi
    sleep 1
done
echo "Startup unconfirmed. Check approval and launchctl as described in README.md."
exit 1
